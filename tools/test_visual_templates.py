"""Check the visual-only auction template supplement with synthetic local XML."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
PROBE = """
local R = dofile("tools/entry_runner.lua")
for _,client in ipairs({"era","forever"}) do
    for _,mode in ipairs({"local", "fallback", "ordinary"}) do
        local era = client == "era"
        local name = era and "AuctionTabTemplate" or "AuctionHouseFrameDisplayModeTabTemplate"
        local job = {client=client, source=mode=="local" and os.getenv("CT_TEST_XML") or nil}
        local prepare = mode~="ordinary" and assert(loadfile("tools/visual/templates.lua"))(".", job) or nil
        local function probe(ctx)
            local host = CreateFrame("Frame", "Host", UIParent)
            local tab = CreateFrame("Button", "HostTab", host, name)
            if mode=="ordinary" then
                assert(tab:GetHeight()==0, "supplement escaped visual run")
                return
            end
            tab:SetText("Sample")
            PanelTemplates_TabResize(tab, 0)
            assert(tab:GetText()=="Sample" and tab.Text:GetText()=="Sample", "label missing")
            assert(tab:GetWidth() >= tab.Text:GetStringWidth() and tab:GetWidth() > 30, "zero text width")
            assert(tab:GetHeight()==(mode=="local" and 33 or 32), "wrong layout")
            assert(not tab:GetScript("OnLoad") and not _G.VisualExecuted, "script escaped")
            if mode=="local" then
                assert(tab.Left:GetTexture()=="Interface/Example", "texture reference")
                local x, y, _, bottom, right = tab.Left:GetTexCoord()
                assert(x==.25 and y==0 and right==.75 and bottom==1, "UV")
                assert(tab.Right:GetAtlas()=="uiframe-tab-right", "atlas")
            end
        end
        local toc = "examples/HelloCT/HelloCT_"..(era and "Vanilla" or "Camelot")..".toc"
        local r = R.run({toc=toc, level=9, steps={{hook="test"}}},
            {addonName="HelloCT", prepare=prepare, hooks={test=probe}})
        assert(r.ok, client.." "..mode.." "..tostring(r.error or r.steps[1].detail))
    end
end
"""


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class VisualTemplates(unittest.TestCase):
    def test_local_xml_census_and_ordinary_clients(self):
        with tempfile.TemporaryDirectory() as directory:
            for path, base in [("Blizzard_FrameXML/Classic/CharacterFrameTemplates.xml", "CharacterFrameTabButtonTemplate"),
                               ("Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml", "PanelTabButtonTemplate")]:
                file = Path(directory) / "Interface/AddOns" / path
                file.parent.mkdir(parents=True)
                file.write_text(f"""<Ui><Button name="{base}" virtual="true">
                    <Size x="10" y="33"/>
                    <Layers><Layer level="BACKGROUND">
                        <Texture parentKey="Left" file="Interface/Example">
                            <Size x="15" y="32"/><TexCoords left=".25" right=".75" top="0" bottom="1"/>
                        </Texture>
                        <Texture parentKey="Right" atlas="uiframe-tab-right" useAtlasSize="true"/>
                    </Layer></Layers>
                    <Scripts><OnLoad>VisualExecuted=true</OnLoad></Scripts>
                    <ButtonText parentKey="Text"/>
                    </Button></Ui>""", encoding="utf-8")
            result = subprocess.run(["luajit", "-e", PROBE], cwd=ROOT, env=dict(os.environ, CT_TEST_XML=directory),
                                    text=True, capture_output=True, timeout=60)
            self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
