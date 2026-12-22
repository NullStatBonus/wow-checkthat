"""Static window inventory: selected TOCs, templates, Lua literals and gating."""
from pathlib import Path
import shutil
import tempfile
import unittest

from window_inventory import discover


@unittest.skipUnless(shutil.which("luajit"), "needs luajit for stock TOC selection")
class WindowInventory(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def write(self, path, text):
        target = self.root / "Interface/AddOns" / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)

    def test_selected_and_excluded_sources(self):
        self.write("Blizzard_Test/Blizzard_Test_Vanilla.toc", """## LoadOnDemand: 1
Bootstrap.xml [Bootstrap]
[Game]/Panel.xml
Future.lua [AllowLoadGameType whollyUnknown, mainline]
Excluded.xml [AllowLoadGameType mainline]
""")
        self.write("Blizzard_Test/Blizzard_Test_Mainline.toc", """## LoadOnDemand: 1
[Game]/Panel.xml
""")
        self.write("Blizzard_Test/Bootstrap.xml", '<Ui><Frame name="Early" parent="UIParent"/></Ui>')
        self.write("Blizzard_Test/Vanilla/Panel.xml", """<Ui>
    <Include file="Nested.xml"/>
    <Frame name="EraPanel" parent="UIParent" inherits="PanelTemplate">
        <Frames><Button name="$parentTab1" inherits="TabButtonTemplate"/></Frames>
    </Frame>
</Ui>
""")
        self.write("Blizzard_Test/Vanilla/Nested.xml", """<Ui>
    <Frame name="PanelTemplate" virtual="true">
        <Frames>
            <Button parentKey="BuyTab" inherits="TabButtonTemplate"/>
            <Button name="$parentCloseButton"/>
        </Frames>
    </Frame>
    <Script file="Other.lua"/>
</Ui>
""")
        self.write("Blizzard_Test/Vanilla/Other.lua", """--[=[
CreateFrame("Frame", "Commented", UIParent)
]=]
local alias = CreateFrame("Frame", nil, UIParent)
if SomeUnknownCondition() then
    CreateFrame("Frame", "DynamicCandidate", UIParent)
end
UIPanelWindows["EraPanel"] = {}
StaticPopupDialogs["EXAMPLE_CONFIRM"] = {}
EraPanel:RegisterEvent("BAG_UPDATE")
function ShowEraPanel()
    ShowUIPanel(EraPanel)
end
""")
        self.write("Blizzard_Test/Future.lua", 'CreateFrame("Frame", "UnknownGateCandidate", UIParent)')
        self.write("Blizzard_Test/Camelot/Panel.xml", '<Ui><Frame name="ForeverPanel" parent="UIParent"/></Ui>')
        self.write("Blizzard_Test/Excluded.xml", '<Ui><Frame name="ExcludedPanel" parent="UIParent"/></Ui>')
        self.write("Blizzard_Test/AbsentFromToc.xml", '<Ui><Frame name="NoSourceReachability"/></Ui>')
        rows = discover("era", self.root)
        by_name = {row["name"]: row for row in rows}
        self.assertEqual(list(by_name), sorted(by_name))
        self.assertEqual(rows, discover("era", self.root))
        self.assertEqual(by_name["Early"]["load"], "startup")
        self.assertEqual(by_name["EraPanel"]["load"], "lod")
        self.assertEqual(by_name["EraPanel"]["kind"], "panel")
        self.assertEqual(by_name["EraPanel"]["controls"],
                         ["EraPanel.BuyTab", "EraPanelCloseButton", "EraPanelTab1"])
        self.assertEqual(by_name["EraPanel.BuyTab"]["kind"], "tab")
        self.assertEqual(by_name["EraPanel.BuyTab"]["parent"], "EraPanel")
        self.assertTrue(by_name["EraPanel.BuyTab"]["source"].endswith("Nested.xml:4"))
        self.assertTrue(by_name["EraPanel.BuyTab"]["instance"].endswith("Panel.xml:3"))
        self.assertEqual(by_name["EraPanel"]["triggers"], ["BAG_UPDATE", "ShowEraPanel", "ShowUIPanel"])
        self.assertEqual(by_name["DynamicCandidate"]["source"],
                         "Interface/AddOns/Blizzard_Test/Vanilla/Other.lua:6")
        self.assertEqual(by_name["UnknownGateCandidate"]["load"], "lod")
        self.assertEqual(by_name["StaticPopupDialogs.EXAMPLE_CONFIRM"]["kind"], "dialog")
        self.assertEqual(by_name["ForeverPanel"]["load"], "unavailable")
        self.assertEqual(by_name["ExcludedPanel"]["load"], "unavailable")
        for ignored in ("Commented", "PanelTemplate", "alias", "NoSourceReachability"):
            self.assertNotIn(ignored, by_name)
        forever = {row["name"]: row for row in discover("forever", self.root)}
        self.assertEqual(forever["ForeverPanel"]["load"], "lod")
        self.assertEqual(forever["EraPanel"]["load"], "unavailable")

    def test_mixed_case_toc_selection_and_xml_includes(self):
        self.write("Blizzard_Mixed/Blizzard_mIXED_vAnIlLa.ToC", """## LoadOnDemand: 1
[Family]/pANEL.XML
""")
        self.write("Blizzard_Mixed/Blizzard_MIXED_Camelot.TOC", """## LoadOnDemand: 1
[Game]/pANEL.XML
""")
        self.write("Blizzard_Mixed/Blizzard_Mixed.toc", "Plain.xml")
        self.write("Blizzard_Mixed/Plain.xml", '<Ui><Frame name="PlainCandidate"/></Ui>')
        self.write("Blizzard_Mixed/Classic/Panel.xml", '<Ui><Include file="sUB/nESTED.xML"/></Ui>')
        self.write("Blizzard_Mixed/Classic/Sub/Nested.xml", '<Ui><Frame name="EraMixed"/></Ui>')
        self.write("Blizzard_Mixed/Camelot/Panel.xml", '<Ui><Include file="sUB/nESTED.xML"/></Ui>')
        self.write("Blizzard_Mixed/Camelot/Sub/Nested.xml", '<Ui><Frame name="ForeverMixed"/></Ui>')
        for client, active, inactive, folder in (("era", "EraMixed", "ForeverMixed", "Classic"),
                                                 ("forever", "ForeverMixed", "EraMixed", "Camelot")):
            with self.subTest(client=client):
                rows = {row["name"]: row for row in discover(client, self.root)}
                self.assertEqual(rows[active]["load"], "lod")
                self.assertEqual(rows[inactive]["load"], "unavailable")
                self.assertEqual(rows["PlainCandidate"]["load"], "unavailable")
                self.assertEqual(rows[active]["source"],
                                 f"Interface/AddOns/Blizzard_Mixed/{folder}/Sub/Nested.xml:1")

    def test_intrinsic_roots_canonical_tabs_and_registration_only(self):
        self.write("Blizzard_Theme/Blizzard_Theme.toc", "Frames.xml\nPanels.lua")
        self.write("Blizzard_Theme/Frames.xml", """<Ui>
    <Frame name="UIThemeContainerFrame" intrinsic="true"/>
    <UIThemeContainerFrame name="GossipLike" parent="UIParent">
        <Frames>
            <Button name="$parentBuyTab" parentKey="BuyTab" inherits="TabButtonTemplate"/>
        </Frames>
    </UIThemeContainerFrame>
    <MovieFrame name="MovieLike"/>
</Ui>
""")
        self.write("Blizzard_Theme/Panels.lua", """UIPanelWindows["GossipLike"] = {}
UIPanelWindows["UnresolvedPanel"] = {}
function PanelMixin:OnLoad()
    RegisterUIPanel(self, {})
end
""")
        rows = {row["name"]: row for row in discover("forever", self.root)}
        self.assertNotIn("UIThemeContainerFrame", rows)
        self.assertNotIn("self", rows)
        self.assertEqual(rows["MovieLike"]["kind"], "window")
        self.assertEqual(rows["GossipLike"]["kind"], "panel")
        self.assertEqual(rows["GossipLike"]["controls"], ["GossipLike.BuyTab"])
        self.assertEqual(rows["GossipLike.BuyTab"]["aliases"], ["GossipLikeBuyTab"])
        self.assertNotIn("GossipLikeBuyTab", rows)
        self.assertEqual(rows["UnresolvedPanel"]["basis"], "registration-only")

    def test_named_nested_controls_and_explicit_ui_parent(self):
        self.write("Blizzard_Test/Blizzard_Test.toc", "Frames.xml")
        self.write("Blizzard_Test/Frames.xml", """<Ui>
    <Frame name="Root" parent="UIParent">
        <Frames>
            <ScrollFrame name="VisibleScroll" parentKey="Scroll"/>
            <Frame name="Popup" parent="UIParent">
                <Frames><Button name="PopupButton"/></Frames>
            </Frame>
        </Frames>
    </Frame>
</Ui>
""")
        rows = {row["name"]: row for row in discover("era", self.root)}
        self.assertEqual(rows["Root"]["controls"], ["Root.Scroll"])
        self.assertEqual(rows["Root"]["control_aliases"], {"VisibleScroll": "Root.Scroll"})
        self.assertEqual(rows["Popup"]["parent"], "UIParent")
        self.assertEqual(rows["Popup"]["controls"], ["PopupButton"])
        self.assertNotIn("VisibleScroll", rows)

    def test_top_level_keyed_child_has_explicit_named_parent(self):
        self.write("Blizzard_Test/Blizzard_Test.toc", "Frames.xml")
        self.write("Blizzard_Test/Frames.xml", """<Ui>
    <Frame name="Root" parent="UIParent"/>
    <Frame parentKey="UpgradesTab" parent="Root">
        <Frames><Button parentKey="Action"/></Frames>
    </Frame>
    <Frame parentKey="Implicit"/>
    <Frame parent="Root"/>
    <Frame parentKey="Virtual" parent="Root" virtual="true"/>
</Ui>
""")
        rows = {row["name"]: row for row in discover("era", self.root)}
        self.assertEqual(set(rows), {"Root", "Root.UpgradesTab"})
        self.assertEqual(rows["Root"]["controls"], ["Root.UpgradesTab"])
        self.assertEqual(rows["Root.UpgradesTab"]["parent"], "Root")
        self.assertEqual(rows["Root.UpgradesTab"]["controls"], ["Root.UpgradesTab.Action"])
        self.assertTrue(rows["Root.UpgradesTab"]["source"].endswith("Frames.xml:3"))

    def test_native_lua_frame_type_names_are_case_insensitive(self):
        self.write("Blizzard_Test/Blizzard_Test.toc", "Frames.lua")
        self.write("Blizzard_Test/Frames.lua", """CreateFrame("FRAME", "CaseWindow", UIParent)
CreateFrame("button", "CaseWindowTab1", CaseWindow, "TabButtonTemplate")
CreateFrame("UnknownType", "NotAWidget", UIParent)
""")
        for client in ("era", "forever"):
            with self.subTest(client=client):
                rows = {row["name"]: row for row in discover(client, self.root)}
                self.assertEqual(rows["CaseWindow"]["kind"], "ui-parent-child")
                self.assertEqual(rows["CaseWindow"]["controls"], ["CaseWindowTab1"])
                self.assertEqual(rows["CaseWindowTab1"]["kind"], "tab")
                self.assertEqual(rows["CaseWindowTab1"]["parent"], "CaseWindow")
                self.assertNotIn("NotAWidget", rows)

    def test_named_lua_frame_does_not_infer_local_parent_or_function(self):
        self.write("Blizzard_Test/Blizzard_Test.toc", "Frames.lua")
        self.write("Blizzard_Test/Frames.lua", """local hiddenParent = CreateFrame("Frame", nil, UIParent)
local function Build()
    CreateFrame("Frame", "LiteralWindow", hiddenParent)
end
local function CreateFrame() end
CreateFrame("Frame", "ShadowedCall", UIParent)
""")
        rows = {row["name"]: row for row in discover("era", self.root)}
        self.assertEqual(rows["LiteralWindow"]["parent"], "")
        self.assertNotIn("hiddenParent", rows)
        self.assertNotIn("ShadowedCall", rows)


if __name__ == "__main__":
    unittest.main()
