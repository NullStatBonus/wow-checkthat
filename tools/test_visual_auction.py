"""Opt-in browser check for a dependent addon on the pinned auction host."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from types import SimpleNamespace
import unittest

import ct
from visual.proof import Proof


CORE = """
local _, ns = ...
local listener = CreateFrame("Frame")
listener:RegisterEvent("AUCTION_HOUSE_SHOW")
listener:SetScript("OnEvent", function()
    if ns.button then return end
    local host = rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
    if not host then return end
    local last = host.AuctionsTab or AuctionFrameTab3
    if not last then return end
    local button = CreateFrame("Button", "StockAuctionAddonButton", host, "UIPanelButtonTemplate")
    button:SetSize(100, 24)
    button:SetPoint("LEFT", last, "RIGHT", 5, 0)
    button:SetText("Addon tab")
    button:SetScript("OnClick", function(self)
        ns.clicked = (ns.clicked or 0) + 1
        self:SetText("Clicked")
    end)
    ns.button = button
end)
"""

TEST = """
local ct = ...
ct.test("dependent addon button on stock auction host", {
    level = 9, scenario = "auction.open", predicts = {"auction.click"},
}, function(ctx)
    ctx.run("start", {plan = "Auction attachment"})
    if GameEvent and GameEvent.InitEvents then GameEvent.InitEvents() end
    local addon = select(4, GetBuildInfo()) >= 16000 and "Blizzard_AuctionHouseUI" or "Blizzard_AuctionUI"
    ctx.eq(C_AddOns.IsAddOnLoaded(addon), false, "auction not preloaded")
    ctx.state({auctions = {open = true}})
    local host = rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
    ctx.ok(host and host:IsShown(), "stock host open")
    ctx.eq(C_AddOns.IsAddOnLoaded(addon), true, "stock loaded")
    local button = ctx.ns.button
    ctx.ok(button and button:IsVisible() and button:GetParent() == host, "dependent button on host")
    ctx.eq(button:GetText(), "Addon tab")
    assert(ctx.capture("auction.click", {AddonTab = button}), "real browser click")
    ctx.eq(ctx.ns.clicked, 1, "dependent button clicked once")
    ctx.eq(button:GetText(), "Clicked", "callback changed label")
    ctx.state({auctions = {open = false}})
    ctx.eq(button:IsVisible(), false, "button hides with stock host")
    ctx.state({auctions = {open = true}})
    ctx.eq(ctx.ns.button, button, "same dependent button on reopen")
    ctx.ok(button:IsVisible(), "button visible after reopening")
    ctx.eq(button:GetText(), "Clicked")
    ctx.eq(ctx.ns.clicked, 1, "reopening does not invoke callback")
    ctx.run("end")
end)
"""


class VisualAuction(unittest.TestCase):
    def test_stock_host_accepts_real_browser_click(self):
        # The visual workflow runs one required client per parallel job.
        selected = os.environ.get("CT_VISUAL_CLIENT")
        clients = (selected,) if selected else ("era", "forever")
        missing = self.fail if selected else self.skipTest
        if not all(os.environ.get("CT_UI_SOURCE_" + c.upper()) for c in clients):
            missing("Pinned UI sources required")
        if not (shutil.which("luajit") and shutil.which("node")):
            missing("LuaJIT and Node required")
        browser = "if (!require('fs').existsSync(require('playwright').chromium.executablePath())) process.exit(1)"
        if subprocess.run(["node", "-e", browser], capture_output=True).returncode:
            missing("Playwright Chromium required")
        with tempfile.TemporaryDirectory(prefix="ct-auction-visual-") as directory:
            addon = Path(directory).resolve() / "AuctionAttachment"
            addon.mkdir()
            (addon / "Core.lua").write_text(CORE)
            (addon / "tests").mkdir()
            (addon / "tests/test_auction.lua").write_text(TEST)
            for suffix, interface in (("Vanilla", 11509), ("Camelot", 16001)):
                (addon / f"AuctionAttachment_{suffix}.toc").write_text(f"## Interface: {interface}\nCore.lua\n")
            # A single card is enough to correlate the real input and callback.
            spec = dict(target="AddonTab", at="before", checks=[
                dict(id="text", kind="text", equals="Addon tab"),
                dict(id="pointer", kind="receivesPointer"),
                dict(id="fit", kind="fits"),
            ], input=dict(id="click", kind="click", at="center", callbacks=1))
            step = dict(id="auction.click", title="Click dependent button", visual=spec,
                        action=dict(kind="manual", text="Click Addon tab."),
                        expect="The label changes.", verify=["player"])
            plan = dict(ct=2, addon=addon.name, title="Auction attachment",
                        sections=[dict(id="auction", steps=[step])])
            artifact = addon / "test.ct"
            artifact.write_text(ct.encode(plan))
            artifact.with_suffix(".review.json").write_text(json.dumps({"format": 1, "cards": {
                step["id"]: {"scenario": "auction.open", "check": "dependent button clicked once"}
            }}))
            def exercise(client):
                expected = {(client, "auction.open", step["id"]): spec}
                required = {client: {"auction.open": {"checks": [
                    "dependent button clicked once", "callback changed label",
                    "same dependent button on reopen", "button visible after reopening",
                ]}}}
                checkpoints = {client: {"auction.open": dict(plan=plan, cards=[
                    dict(step=step, check="dependent button clicked once")])}}
                args = SimpleNamespace(addon=str(addon), visual_profile="synthetic",
                                       hooks=None, scenarios=None, faults=None, out=None, wow=None, art=None)
                proof = Proof(args, expected, dict(plan=str(artifact), artifact=str(artifact)), {})
                got = ct.addon_tests(str(addon), client=client, jobs=1, force_errors=True, pin_ui_source=True,
                                     check_scenarios=required, checkpoints=checkpoints, visual=proof)
                return got["results"], proof.finish()

            for client, (results, cases) in ct.by_client(clients, exercise).items():
                with self.subTest(client=client):
                    result, = results
                    case, = cases
                    self.assertEqual(result["client"], client)
                    self.assertTrue(result["ok"], (result, case))
                    self.assertEqual(case["status"], "pass", case)
                    self.assertEqual(case["callbacks"], 1, case)


if __name__ == "__main__":
    unittest.main()
