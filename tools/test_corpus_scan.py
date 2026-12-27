"""Tests for tools/corpus_scan.py and tools/coverage.py (#395, #394)."""
import contextlib
import csv
import io
import json
import os
import subprocess
import shutil
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import corpus_scan as cs  # noqa: E402
import coverage as cov  # noqa: E402

CENSUS = {
    "functions": {"CreateFrame", "GetItemInfo", "max", "UnitName"},
    "namespaces": {"C_Timer": {"After"}},
    "frames": {"UIParent"}, "tables": {"BackdropTemplateMixin"}, "values": {"WOW_PROJECT_ID"},
    "strings": {"CANCEL"}, "enums": {"PowerType"}, "events": {"PLAYER_LOGIN"},
    "templates": {"BackdropTemplate"}, "methods": {"SetPoint"}, "scripts": {"OnEvent"},
}


def write(root, rel, text):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text)


class LexTest(unittest.TestCase):
    def test_comments_drop_and_strings_become_placeholders(self):
        code, strings = cs.lex_lua('a("x") -- GetItemInfo()\n--[[ UnitName() ]] b([[long]]) c(\'y\\\'z\')')
        self.assertNotIn("GetItemInfo", code)
        self.assertNotIn("UnitName", code)
        self.assertEqual(strings, ["x", "long", "y\\'z"])


class ScanTest(unittest.TestCase):
    def scan(self, src):
        found = {}
        cs.scan_lua(src, CENSUS, found)
        return found

    def test_table_calls_require_a_global_receiver_and_an_invocation(self):
        census = dict(CENSUS, table_methods={"table": {"freeze", "insert"}, "Util": {"Run", "Other"}})
        found = {}
        cs.scan_lua("""
            if table.freeze then table.freeze(mixin) end
            _G.Util.Run()
            local function hide(table) table.insert(list, item) end
            function Util.Other() end
            if Util.Other then print("Util.Other()") end
            do local Util = {} Util.Other() end
            obj.Util.Other()
            -- Util.Other()
        """, census, found)
        self.assertEqual(found["tableCalls"], {"table.freeze", "Util.Run"})

    def test_optional_hook_name_loop_is_separate_from_direct_calls_and_literal_hooks(self):
        f = self.scan("""
            for _, key in ipairs({ "GetItemInfo", "UnitName", "Unknown" }) do
                if A.HookGlobal(key, callback) then installed[key] = true end
            end
            for _, key in ipairs({ "CreateFrame" }) do print(key) end
            for _, key in ipairs({ "CreateFrame" }) do A.HookGlobal(other, callback) end
            for _, key in ipairs(dynamic) do A.HookGlobal(key, callback) end
            for _, key in ipairs({ choose(1, "CreateFrame", 2) }) do A.HookGlobal(key, callback) end
            do local ipairs = other
                for _, key in ipairs({ "CreateFrame" }) do hooksecurefunc(key, callback) end
            end
        """)
        self.assertEqual(f["hookCandidates"], {"GetItemInfo", "UnitName"})
        self.assertNotIn("api", f)
        self.assertNotIn("hooks", f)

    def test_names_by_category(self):
        f = self.scan('local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")\n'
                      'f:SetPoint("CENTER") f:SetScript("OnEvent", h) f:RegisterEvent("PLAYER_LOGIN")\n'
                      'C_Timer.After(0, g) print(CANCEL, WOW_PROJECT_ID, Enum.PowerType, "%1$s")\n'
                      'Mixin(f, BackdropTemplateMixin)')
        self.assertEqual(f["api"], {"CreateFrame"})
        self.assertEqual(f["cApi"], {"C_Timer.After"})
        self.assertEqual(f["templates"], {"BackdropTemplate"})
        self.assertEqual(f["widgetMethods"], {"SetPoint"})
        self.assertEqual(f["scripts"], {"OnEvent"})
        self.assertEqual(f["events"], {"PLAYER_LOGIN"})
        self.assertEqual(f["frames"], {"UIParent"})
        self.assertEqual(f["tables"], {"BackdropTemplateMixin"})
        self.assertEqual(f["strings"], {"CANCEL"})
        self.assertEqual(f["values"], {"WOW_PROJECT_ID"})
        self.assertEqual(f["enums"], {"PowerType"})
        self.assertIn("format positional %n$", f["lua"])

    def test_a_hooked_global_is_a_hook_not_a_call(self):
        f = self.scan('hooksecurefunc("GetItemInfo", function() end)')
        self.assertEqual(f["hooks"], {"GetItemInfo"})
        self.assertNotIn("api", f)

    def test_hook_owners_are_censused_and_scope_aware(self):
        f = self.scan("""
            hooksecurefunc(_G, "GetItemInfo", h)
            _G.hooksecurefunc(_G.C_Timer, "After", h)
            hooksecurefunc(C_Timer, "Unknown", h)
            hooksecurefunc(other, "UnitName", h)
            hooksecurefunc(C_Timer, dynamic, h)
            function nested(hooksecurefunc) hooksecurefunc("UnitName", h) end
        """)
        self.assertEqual(f["hooks"], {"GetItemInfo", "C_Timer.After"})
        self.assertNotIn("cApi", f)
        self.assertNotIn("hooks", self.scan('local C_Timer = {} hooksecurefunc(C_Timer, "After", h)'))
        self.assertEqual(self.scan('hooksecurefunc(C_Timer, "After", h)')["hooks"], {"C_Timer.After"})

    def test_hook_mixin_is_separate_from_invocation_and_event_field_types(self):
        census = cs.load_census("forever")
        found = {}
        cs.scan_lua('hooksecurefunc(AuraFrameMixin, "AuraFrame_OnLoad", h) local t = "BagIndex"', census, found)
        self.assertEqual(found["hooks"], {"AuraFrameMixin.AuraFrame_OnLoad"})
        self.assertNotIn("BagIndex", found.get("events", set()))

    def test_own_locals_params_and_loop_names_are_not_game_names(self):
        f = self.scan("local max = math.max\nlocal function g(UnitName) return UnitName end\nfor GetItemInfo in x do end")
        self.assertNotIn("api", f)

    def test_a_table_key_is_not_a_game_name(self):
        self.assertNotIn("api", self.scan("local t = { UnitName = 1 }"))
        self.assertEqual(self.scan("if a == UnitName then end")["api"], {"UnitName"})

    def test_a_local_hides_the_global_only_in_its_own_scope(self):
        f = self.scan("local function f(UnitName) return UnitName end\nlocal x = UnitName('player')")
        self.assertEqual(f["api"], {"UnitName"}, "a parameter of one function does not hide the global elsewhere")
        f = self.scan("local function f()\n local GetItemInfo = 1\n return GetItemInfo\nend\nGetItemInfo(1)")
        self.assertEqual(f["api"], {"GetItemInfo"}, "a local inside a function ends with it")
        f = self.scan("for UnitName in x do y(UnitName) end\nz(UnitName)")
        self.assertEqual(f["api"], {"UnitName"}, "a loop name ends with the loop")
        self.assertNotIn("api", self.scan("local UnitName = 1\nif a then z(UnitName) end"), "a file-level local hides the global below it")
        self.assertNotIn("api", self.scan("do\n local function UnitName() end\n h.f = UnitName\nend"), "a local function is visible after its own body")
        self.assertNotIn("api", self.scan("local function f(UnitName) if UnitName then return UnitName end end"), "a name inside the function's own blocks stays hidden")

    def test_an_alias_of_the_global_counts(self):
        self.assertEqual(self.scan("local GetItemInfo = GetItemInfo")["api"], {"GetItemInfo"})


class RankTest(unittest.TestCase):
    def test_a_bundled_library_counts_for_each_addon_and_once_as_a_library(self):
        with tempfile.TemporaryDirectory() as d:
            for name in ("A", "B"):
                write(d, name + "/" + name + ".toc", "## Interface: 11509\ncore.lua\n")
                write(d, name + "/core.lua", "CreateFrame('Frame')")
                write(d, name + "/Libs/LibX-1.0/LibX.lua", "C_Timer.After(1, f)")
            write(d, "R/R.toc", "## Interface: 110100\n")  # a retail-only family is left out
            write(d, "R/core.lua", "GetItemInfo(1)")
            census = {"era": CENSUS}
            fams, libs = cs.collect([(os.path.join(d, n), False) for n in ("A", "B", "R")], census)
            usage, counts = cs.rank(fams, libs, census)
        self.assertEqual(counts, {"era": 2})
        self.assertEqual(usage["era"]["api"]["CreateFrame"], [2, 2, 0])
        self.assertEqual(usage["era"]["cApi"]["C_Timer.After"], [2, 0, 1])
        self.assertNotIn("GetItemInfo", usage["era"]["api"])

    def test_scan_keeps_forever_player_choice_names_before_demand_loading(self):
        for client in cs.CLIENTS:
            surface = cs.load_census(client)
            found = {}
            cs.scan_lua("local p = {PlayerChoiceFrame, GenericPlayerChoiceToggleButton, "
                        "TorghastPlayerChoiceToggleButton, CypherPlayerChoiceToggleButton, "
                        "PlayerChoiceBaseOptionTemplateMixin}", surface, found)
            frames = {"PlayerChoiceFrame", "GenericPlayerChoiceToggleButton",
                      "TorghastPlayerChoiceToggleButton", "CypherPlayerChoiceToggleButton"}
            self.assertEqual(found.get("frames", set()), frames if client == "forever" else set())
            self.assertEqual("PlayerChoiceBaseOptionTemplateMixin" in found.get("tables", set()), client == "forever")

    def test_an_embedded_toc_does_not_add_a_host_client(self):
        with tempfile.TemporaryDirectory() as d:
            write(d, "Host/Host.toc", "## Interface: 16001\nCore.lua\n")
            write(d, "Host/Core.lua", "CreateFrame('Frame')")
            write(d, "Host/Libs/Common/Common.toc", "## Interface: 11509, 16001\nCommon.lua\n")
            write(d, "Host/Libs/Common/Common.lua", "C_Timer.After(1, f)")
            write(d, "Shared/Shared.toc", "## Interface: 11509, 16001\n")
            census = {"era": CENSUS, "forever": CENSUS}
            host = cs.scan_family(os.path.join(d, "Host"), census)
            self.assertEqual(host["clients"], {"forever"})
            fams, libs = cs.collect([(d, False)], census)
            usage, counts = cs.rank(fams, libs, census)
            self.assertEqual(counts, {"era": 1, "forever": 1})
            self.assertEqual(usage["forever"]["cApi"]["C_Timer.After"], [1, 0, 1])
            self.assertEqual(cs.scan_family(os.path.join(d, "Host/Libs/Common"), census)["clients"], set(census))

    def test_toc_clients(self):
        self.assertEqual(cs.toc_clients([("X.toc", "## Interface: 11509, 16001")]), {"era", "forever"})
        self.assertEqual(cs.toc_clients([("X_Camelot.toc", "## Interface: 1")]), {"forever"})


class CoverageTest(unittest.TestCase):
    def test_hardcore_deferral_leaves_shared_death_paths_and_guild_calls_active(self):
        gate = "C_GameRules.IsHardcoreActive"
        prefix = "StaticPopupDialogs.HARDCORE_DEATH_GUILD_HANDOFF."
        hidden = {("tableMethods", prefix + name): gate for name in
                  ("EditBoxOnEnterPressed", "EditBoxOnTextChanged", "OnAccept", "OnShow", "OnUpdate")}
        names = set(hidden) | {("tableMethods", "StaticPopupDialogs.DEATH.OnAccept"),
                               ("tableMethods", prefix + "OnHide"), ("api", "GetDeathStaticPopup"),
                               ("api", "CheckHardcoreGuildLeadStatus"), ("cApi", "C_GuildInfo.SetLeader")}
        capture = {"build": "1", "match": {gate: [False]}}
        self.assertEqual(cov.deferred_features("1", names, capture), hidden)
        capture["match"][gate] = [True]
        self.assertFalse(cov.deferred_features("1", names, capture))

    def test_plunderstorm_defers_only_mode_specific_end_match_map_and_action_paths(self):
        gate = "C_GameRules.IsPlunderstorm"
        paths = {"C_EndOfMatchUI.GetEndOfMatchDetails", "C_WorldLootObject.DoesSlotMatchInventoryType"}
        paths.update("C_WowLabsDataManager." + method for method in (
            "GetConfirmedWoWLabsArea", "GetWoWLabsAreaInfo", "SelectWoWLabsArea",
            "QuerySelectedWoWLabsArea", "QueryWoWLabsAreaInfo", "PushCircleInfoToLua"))
        expected = {("cApi", name): gate for name in paths}
        names = set(expected) | {("cApi", name) for name in (
            gate, "C_ArrowCalloutManager.AcknowledgeCallout", "C_ArrowCalloutManager.HideCallout",
            "C_WorldLootObject.OnWorldLootObjectClick",
            "C_LobbyMatchmakerInfo.IsInQueue", "C_WoWLabsMatchmaking.GetNumPartyInvites",
            "C_WowLabsDataManager.IsInPrematch", "C_WowLabsDataManager.Other")}
        capture = {"build": "1", "match": {gate: [False]}}
        self.assertEqual(cov.deferred_features("1", names, capture), expected)
        self.assertEqual(cov.deferred_features("2", names, capture), {})
        capture["match"][gate] = [True]
        self.assertEqual(cov.deferred_features("1", names, capture), {})

    def test_engraving_gate_only_defers_its_own_rune_event(self):
        gate = "C_Engraving.IsEngravingEnabled"
        missing = ["RUNE_UPDATED", "RUNE_TYPE_UPDATE", "RUNE_POWER_UPDATE"]
        sample = {"build": "1", "n": 1, "v": {"1": False}}
        measured = {gate: {"": sample}}
        scope = cov.event_gaps("1", missing, {}, measured)
        self.assertEqual(scope["deferredBy"], {"RUNE_UPDATED": gate})
        self.assertEqual(scope["active"], missing[1:])
        self.assertEqual(cov.event_gaps("2", missing, {}, measured)["active"], missing)
        sample["v"]["1"] = True
        self.assertEqual(cov.event_gaps("1", missing, {}, measured)["active"], missing)

    def test_catalog_actions_follow_same_build_gates_without_hiding_shared_or_status_signals(self):
        examples = {
            "C_GameRules.IsHardcoreActive": ("HARDCORE_DEATHS", "PLAYER_DEAD"),
            "C_GameRules.IsPlunderstorm": ("SHOW_END_OF_MATCH_UI", "ACTIVE_GAME_MODE_UPDATED"),
            "C_ClubFinder.IsEnabled": ("CLUB_FINDER_APPLICATIONS_UPDATED", "CLUB_FINDER_ENABLED_OR_DISABLED"),
            "C_GuildBank.IsGuildBankEnabled": ("GUILDBANK_UPDATE_TEXT", "GUILDBANKLOG_UPDATE"),
            "C_ChallengeMode.IsChallengeModeEnabled": ("CHALLENGE_MODE_LEADERS_UPDATE", "LFG_UPDATE"),
            "C_RecentAllies.IsSystemSupported": ("RECENT_ALLY_DATA_UPDATED", "RECENT_ALLIES_SYSTEM_STATUS_UPDATED"),
            "C_RecruitAFriend.IsSystemSupported": ("RAF_REWARD_CLAIM_FAILED", "RAF_SYSTEM_ENABLED_STATUS"),
            "C_PlayerInfo.IsTradingPostAvailable": ("PERKS_PROGRAM_PURCHASE_SUCCESS", "PERKS_PROGRAM_DISABLED"),
            "C_EncounterTimeline.IsFeatureAvailable": ("ENCOUNTER_TIMELINE_EVENT_HIGHLIGHT", "ENCOUNTER_TIMELINE_STATE_UPDATED"),
        }
        names = [event for pair in examples.values() for event in pair] + ["CLUB_FINDER_UNKNOWN", "CHEST_REWARDS_UPDATED_FROM_SERVER"]
        for gate, (action, status) in examples.items():
            with self.subTest(gate=gate):
                capture = {"build": "1", "match": {gate: [False]}}
                scope = cov.event_gaps("1", names, capture, {})
                self.assertEqual(scope["deferredBy"], {action: gate})
                self.assertEqual(scope["active"], [e for e in names if e != action])
                self.assertIn(status, scope["active"])
                self.assertEqual(cov.event_gaps("2", names, capture, {})["active"], names)
                capture["match"][gate] = [True]
                self.assertEqual(cov.event_gaps("1", names, capture, {})["active"], names)

    def test_recruitment_limits_require_support_but_status_stays_visible(self):
        gate = "C_RecruitAFriend.IsSystemSupported"
        names = ["RAF_SYSTEM_INFO_UPDATED", "RAF_SYSTEM_ENABLED_STATUS"]
        capture = {"build": "1", "match": {gate: [False]}}
        scope = cov.event_gaps("1", names, capture, {})
        self.assertEqual(scope["deferredBy"], {names[0]: gate})
        self.assertEqual(scope["active"], names[1:])
        self.assertEqual(cov.event_gaps("2", names, capture, {})["active"], names)
        capture["match"] = {"C_RecruitAFriend.IsRecruitingEnabled": [False]}
        self.assertEqual(cov.event_gaps("1", names, capture, {})["active"], names)

    def test_duplicate_hardcore_samples_keep_death_alerts_active(self):
        gate = "C_GameRules.IsHardcoreActive"
        capture = {"build": "1", "match": {gate: [False]}}
        for build in ("1", "2"):
            measured = {gate: {"": {"build": build, "n": 1, "v": {"1": False}}}}
            names = ["HARDCORE_DEATHS"]
            self.assertEqual(cov.event_gaps("1", names, capture, measured)["active"], names)

    def test_event_scope_requires_exact_gates_and_keeps_raw_gaps(self):
        gate = "C_ChallengeMode.IsChallengeModeEnabled"
        timeline = "C_EncounterTimeline.IsFeatureAvailable"
        missing = ["CHALLENGE_MODE_START", "ENCOUNTER_TIMELINE_EVENT_ADDED", "CHALLENGE_MODE_UNKNOWN",
                   "LFG_UPDATE", "CALENDAR_UPDATE_GUILD_EVENTS"]
        capture = {"build": "1", "match": {gate: [False], "C_EncounterTimeline.IsFeatureEnabled": [False],
                                          "C_LFGInfo.IsLFDEnabled": [False], "C_GuildInfo.AreGuildEventsEnabled": [False]}}
        measured = {timeline: {"": {"build": "1", "n": 1, "v": {"1": False}}}}
        def scope():
            return cov.event_gaps("1", missing, capture, measured)
        self.assertEqual(scope()["deferredBy"], {missing[0]: gate, missing[1]: timeline})
        self.assertEqual(scope()["active"], missing[2:])
        for bad in (0, None, "false", True):
            measured[timeline][""]["v"]["1"] = bad
            self.assertEqual(scope()["active"], missing[1:])
        measured[timeline][""]["v"]["1"] = False
        measured[timeline][""]["v"]["2"] = True
        self.assertEqual(scope()["active"], missing[1:])
        del measured[timeline][""]["v"]["2"]
        capture["match"][timeline] = [True]
        self.assertEqual(scope()["active"], missing[1:])
        del capture["match"][timeline]
        measured[timeline][""]["build"] = "2"
        self.assertEqual(scope()["active"], missing[1:])
        for invalid in ([0], [False, False], [], [True], None):
            capture["match"][gate] = invalid
            self.assertEqual(scope()["active"], missing)
        capture["match"][gate] = [False]
        capture["value"] = {gate: [True]}
        self.assertEqual(scope()["active"], missing)
        capture["build"] = "2"
        del capture["value"]
        self.assertEqual(scope()["active"], missing)

    def test_restricted_combat_events_stay_in_the_raw_delivery_denominator(self):
        restriction = "C_CombatLog.IsCombatLogRestricted"
        capture = {"build": "1", "value": {restriction: [True]}}
        missing = ["COMBAT_LOG_EVENT", "COMBAT_LOG_EVENT_UNFILTERED", "COMBAT_LOG_OTHER"]
        result = cov.event_gaps("1", missing, capture, {})
        self.assertEqual(result["restrictedBy"], dict.fromkeys(missing[:2], restriction))
        self.assertEqual(result["active"], missing[2:])
        self.assertEqual(len(missing), 3)
        for invalid in ([1], [False], [True, True]):
            capture["value"][restriction] = invalid
            self.assertEqual(cov.event_gaps("1", missing, capture, {})["active"], missing)

    def test_catalog_keeps_unused_events_separate_and_runs_listener_once(self):
        rows = ("load\tPLAYER_LOGIN\t0\t\nload\tPLAYER_LOGIN\t0\t\n"
                "incoming-extra\tBAG_UPDATE\t0\t\nload\tUNKNOWN\t0\t\n")
        with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)) as run:
            used = cov.event_delivery("era", {"PLAYER_LOGIN": [9], "UNKNOWN": [1]}, inventory=True)
        run.assert_called_once()
        self.assertEqual((used["names"], used["observed"], used["payloadMismatches"]), (2, 2, []))
        catalog = used["catalog"]
        self.assertEqual(catalog["observed"], 2)
        self.assertEqual(catalog["names"], len(catalog["unobserved"]) + 2)
        self.assertEqual(catalog["inboundOnly"], ["BAG_UPDATE"])
        self.assertEqual(catalog["withoutInboundShare"], cov.share(1, catalog["names"]))
        self.assertNotIn("UNKNOWN", catalog["triggers"])
        self.assertEqual([m["event"] for m in catalog["payloadMismatches"]], ["BAG_UPDATE"])
        self.assertIn("PLAYER_LOGOUT", catalog["unobserved"])

    def test_catalog_requires_matching_identity_even_with_no_usage(self):
        surface = {"client": "era", "interface": 11509, "build": "1"}
        for key, value in (("client", "forever"), ("interface", 16001), ("build", "2")):
            manifest = {**surface, key: value, "events": {}}
            with self.subTest(key=key), mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout="")), \
                    mock.patch.object(cov.json, "load", side_effect=[surface, manifest]):
                with self.assertRaisesRegex(ValueError, "event catalog"):
                    cov.event_delivery("era", {}, inventory=True)

    def test_event_payload_checks_cover_every_callback_and_optional_arguments(self):
        rows = ("cast\tUNIT_SPELLCAST_CHANNEL_STOP\t4\ncast\tUNIT_SPELLCAST_CHANNEL_STOP\t5\n"
                "cast\tUNIT_SPELLCAST_CHANNEL_STOP\t3\nload\tPLAYER_LOGIN\t1\n"
                "load\tPLAYER_LOGIN\t0\nload\tIGNORED\t4\nload\tUNKNOWN\t2\n")
        with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)):
            report = cov.event_delivery("era", {"UNIT_SPELLCAST_CHANNEL_STOP": [1], "PLAYER_LOGIN": [2], "UNKNOWN": [1]})
        self.assertEqual(report["observed"], 3)
        self.assertEqual(report["payloadUnchecked"], ["UNKNOWN"])
        self.assertEqual(report["payloadTypeUnchecked"], ["PLAYER_LOGIN", "UNIT_SPELLCAST_CHANNEL_STOP", "UNKNOWN"])
        self.assertEqual(report["payloadMismatches"], [
            {"event": "PLAYER_LOGIN", "trigger": "load", "received": 1, "required": 0, "maximum": 0},
            {"event": "UNIT_SPELLCAST_CHANNEL_STOP", "trigger": "cast", "received": 3, "required": 4, "maximum": 5},
        ])

    def test_event_samples_compare_exact_current_signatures_only(self):
        name = "CANCEL_PLAYER_COUNTDOWN"
        rows = ["test\t" + name + "\t2\tnil,boolean"]
        data = {name: {"2:nil,boolean": 2, "3:nil,boolean,nil": 1, "2:secret,boolean": 1},
                "ACCOUNT_MONEY": {"0:": 1}}
        report = cov.compare_event_types("era", data, rows)
        self.assertEqual(report[name], {"2:nil,boolean": "matched", "3:nil,boolean,nil": "different",
                                        "2:secret,boolean": "opaque"})
        self.assertEqual(report["ACCOUNT_MONEY"], {"0:": "unmodeled"})
        self.assertEqual(report["HONOR_LEVEL_UPDATE"], {})
        self.assertNotIn("PLAYERBANKBAGSLOTS_CHANGED", report)
        for bad in ({"PLAYERBANKBAGSLOTS_CHANGED": {"0:": 1}}, {name: {"1:private": 1}},
                    {name: {"1:nil,boolean": 1}}, {name: {"0:": True}}, {name: {"0:": 0}}, {name: []}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                cov.compare_event_types("era", bad, rows)

    @staticmethod
    def forever_build():
        with open(os.path.join(cov.HERE, "clients", "forever.json"), encoding="utf-8") as f:
            return json.load(f)["build"]

    def test_event_type_cli_uses_current_build_and_excludes_injected_rows(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "CTProbe.lua")
            args = ["--client", "forever", "--event-types", path]
            current = self.forever_build()
            for build, trigger, code in (("1.60.1.71427", "cast", 2), (current, "incoming-cast", 1),
                                         (current, "cast", 0)):
                with open(path, "w") as f:
                    f.write('CTProbeDB = {private="hidden", eventTypes={["%s"]={CANCEL_PLAYER_COUNTDOWN='
                            '{["2:nil,boolean"]=1}}}}' % build)
                with mock.patch.object(cov, "event_rows", return_value=[
                        trigger + "\tCANCEL_PLAYER_COUNTDOWN\t2\tnil,boolean"]), \
                        mock.patch("sys.stderr"), mock.patch("builtins.print") as output:
                    if code == 2:
                        with self.assertRaises(SystemExit) as error:
                            cov.main(args)
                        self.assertEqual(error.exception.code, 2)
                    else:
                        self.assertEqual(cov.main(args), code)
                        self.assertNotIn("hidden", output.call_args.args[0])
                        self.assertIn("matched" if not code else "unmodeled", output.call_args.args[0])

    def test_event_session_cli_never_credits_old_or_related_callbacks(self):
        current = self.forever_build()
        header = """CTProbeDB={eventTypes={["%s"]={CANCEL_PLAYER_COUNTDOWN={["0:"]=1}}},
            eventTypeSessions={["%s"]={private="hidden",registered={
            CANCEL_PLAYER_COUNTDOWN=true,PLAYER_SOFT_INTERACT_CHANGED=true,UNIT_SPELLCAST_CHANNEL_STOP=true,
            UNIT_SPELLCAST_EMPOWER_STOP=true,UPDATE_EXPANSION_LEVEL=true,PLAYERBANKBAGSLOTS_CHANGED=%s,
            BANK_TABS_CHANGED=true},controls={BANK_TABS_CHANGED=2},dropped=%d,samples={%s}}}}"""
        name = "CANCEL_PLAYER_COUNTDOWN"
        matched = name + '={["0:"]=3}'
        with tempfile.TemporaryDirectory() as d, mock.patch.object(cov, "event_rows", return_value=[
                "cancel\tCANCEL_PLAYER_COUNTDOWN\t0\t", "incoming-bank\tPLAYERBANKBAGSLOTS_CHANGED\t0\t"]):
            path = os.path.join(d, "CTProbe.lua")
            args = ["--client", "forever", "--event-session", path]
            for accepted, drops, samples, code in [
                    ("true", 0, "", 1), ("false", 0, matched, 1), ("true", 1, matched, 1),
                    ("true", 0, 'PLAYERBANKBAGSLOTS_CHANGED={["0:"]=1}', 1), ("true", 0, matched, 0)]:
                with self.subTest(samples=samples, accepted=accepted, drops=drops), mock.patch("builtins.print") as output:
                    with open(path, "w") as f:
                        f.write(header % (current, current, accepted, drops, samples))
                    self.assertEqual(cov.main(args), code)
                    result = json.loads(output.call_args.args[0])
                    self.assertNotIn("hidden", str(result))
                    self.assertEqual(result["controls"], {"BANK_TABS_CHANGED": 2})
                    self.assertEqual(result["dropped"], drops)
                    self.assertEqual(result["events"][name], {"0:": "matched"} if samples == matched else {})
                    self.assertEqual(result["listeners"]["PLAYERBANKBAGSLOTS_CHANGED"],
                                     "unavailable" if accepted == "false" else "observed" if "PLAYERBANK" in samples else "quiet")
                    if "PLAYERBANK" in samples:
                        self.assertEqual(result["events"]["PLAYERBANKBAGSLOTS_CHANGED"], {"0:": "unmodeled"})
            with self.assertRaises(SystemExit) as error, mock.patch("sys.stderr"):
                cov.main(["--client", "era", "--event-session", path])
            self.assertEqual(error.exception.code, 2)

    def test_event_session_rejects_inconsistent_evidence(self):
        events = "CANCEL_PLAYER_COUNTDOWN PLAYER_SOFT_INTERACT_CHANGED UNIT_SPELLCAST_CHANNEL_STOP " \
                 "UNIT_SPELLCAST_EMPOWER_STOP UPDATE_EXPANSION_LEVEL ACCOUNT_MONEY SUPER_TRACKING_CHANGED HONOR_LEVEL_UPDATE"
        controls = dict.fromkeys("PLAYER_MONEY QUEST_WATCH_UPDATE PLAYER_PVP_KILLS_CHANGED PLAYER_PVP_RANK_CHANGED".split(), 0)
        registered = dict.fromkeys(events.split() + list(controls), True)
        window = dict(registered=registered, controls=controls, dropped=0, samples={"ACCOUNT_MONEY": {"0:": 2}})
        result = cov.compare_event_session("era", window, [])
        self.assertEqual(result["listeners"]["ACCOUNT_MONEY"], "observed")
        self.assertEqual(result["events"]["ACCOUNT_MONEY"], {"0:": "unmodeled"})
        self.assertEqual(result["samples"], window["samples"])
        for changes in (dict(registered={}), dict(registered=dict(registered, ACCOUNT_MONEY=False)),
                        dict(registered=dict(registered, PLAYER_MONEY=1)), dict(dropped=True), dict(dropped=-1),
                        dict(controls=dict(controls, PLAYER_MONEY=True)), dict(controls=dict(controls, BANK_TABS_CHANGED=0)),
                        dict(registered=dict(registered, PLAYER_MONEY=False), controls=dict(controls, PLAYER_MONEY=1)),
                        dict(samples={"PLAYER_MONEY": {"0:": 1}}), dict(samples={"ACCOUNT_MONEY": {"private": 1}})):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                cov.compare_event_session("era", {**window, **changes}, [])

    def test_event_aliases_use_lua_types_on_both_tracks(self):
        rows = {
            "UNIT_SPELLCAST_STOP": "number,string,number,string",
            "VOICE_CHAT_CHANNEL_VOLUME_CHANGED": "string,number",
            "NEW_HOUSING_ITEM_ACQUIRED": "number,string,string",
            "GOSSIP_CONFIRM": "number,string,string",
            "START_PLAYER_COUNTDOWN": "string,string,number,boolean,nil",
        }
        data = "".join(f"test\t{k}\t{v.count(',') + 1}\t{v}\n" for k, v in rows.items())
        for client in ("era", "forever"):
            with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=data)):
                report = cov.event_delivery(client, {k: [1] for k in rows})
            self.assertEqual([(m["event"], m["index"]) for m in report["payloadTypeMismatches"]], [
                ("GOSSIP_CONFIRM", 3), ("NEW_HOUSING_ITEM_ACQUIRED", 3), ("START_PLAYER_COUNTDOWN", 2),
                ("UNIT_SPELLCAST_STOP", 1), ("UNIT_SPELLCAST_STOP", 4), ("VOICE_CHAT_CHANNEL_VOLUME_CHANGED", 1)])

    def test_event_objects_tokens_and_spell_identifiers(self):
        for client in ("era", "forever"):
            fields = {
                "AZERITE_ITEM_EXPERIENCE_CHANGED": ("table,number,number", 1),
                "AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED": ("table", 1),
                "ENCHANT_SPELL_COMPLETED": ("boolean,table", 2),
                "NAME_PLATE_CREATED": ("table", 1),
                "NAME_PLATE_UNIT_ADDED": ("string", 1),
                "SPELL_RANGE_CHECK_UPDATE": ("string,boolean,boolean", 1),
            }
            if client == "forever":
                fields["NAVIGATION_FRAME_CREATED"] = ("table", 1)
                fields["GARRISON_FOLLOWER_ADDED"] = ("string,string,string,number,number,boolean,string,number", 7)
            rows = ["id\tSPELL_RANGE_CHECK_UPDATE\t3\tnumber,boolean,boolean",
                    "optional\tENCHANT_SPELL_COMPLETED\t2\tboolean,nil"]
            for name, (types, index) in fields.items():
                args = types.split(",")
                rows.append(f"good\t{name}\t{len(args)}\t{types}")
                args[index - 1] = "boolean" if name == "SPELL_RANGE_CHECK_UPDATE" else "number"
                rows.append(f"bad\t{name}\t{len(args)}\t{','.join(args)}")
            with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout="\n".join(rows))):
                report = cov.event_delivery(client, dict.fromkeys(fields, [1]))
            self.assertEqual(report["payloadTypeUnchecked"], [])
            self.assertEqual(report["payloadMismatches"], [])
            self.assertEqual([(m["event"], m["trigger"], m["index"]) for m in report["payloadTypeMismatches"]],
                             sorted((name, "bad", index) for name, (_, index) in fields.items()))

    def test_event_payload_types_are_positional_and_optional(self):
        event = "UNIT_SPELLCAST_CHANNEL_STOP"
        rows = "".join(f"{trigger}\t{event}\t{len(types.split(','))}\t{types}\n" for trigger, types in (
            ("ok", "string,string,number,string,nil"), ("short", "string,string,number,string"),
            ("wrong", "string,string,string,string,boolean"), ("missing", "string,string,nil,string")))
        with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)):
            report = cov.event_delivery("era", {event: [1]})
        self.assertEqual(report["payloadMismatches"], [])
        self.assertEqual(report["payloadTypeUnchecked"], [])
        self.assertEqual(report["payloadTypeMismatches"], [
            {"event": event, "trigger": "missing", "index": 3, "expected": "number", "received": "nil"},
            {"event": event, "trigger": "wrong", "index": 3, "expected": "number", "received": "string"},
            {"event": event, "trigger": "wrong", "index": 5, "expected": "number?", "received": "boolean"},
        ])

    def test_callback_kinds_match_each_build_without_coercing_tokens(self):
        rows = ("bag\tBAG_UPDATE\t1\tstring\n"
                "aura\tUNIT_AURA\t2\tstring,number\n"
                "plate\tNAME_PLATE_UNIT_ADDED\t1\tstring\n"
                "engage\tCANCEL_PLAYER_COUNTDOWN\t2\tnil,boolean\n"
                "secret\tCANCEL_PLAYER_COUNTDOWN\t2\tsecret,boolean\n"
                "cancel\tCANCEL_PLAYER_COUNTDOWN\t2\tnumber,boolean\n")
        weights = {line.split("\t")[1]: [1] for line in rows.splitlines()}
        with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)):
            for client in ("era", "forever"):
                report = cov.event_delivery(client, weights)
                self.assertEqual(report["payloadTypeMismatches"], [
                    {"event": "BAG_UPDATE", "trigger": "bag", "index": 1, "expected": "BagIndex", "received": "string"},
                    {"event": "CANCEL_PLAYER_COUNTDOWN", "trigger": "cancel", "index": 1, "expected": "WOWGUID", "received": "number"},
                    {"event": "UNIT_AURA", "trigger": "aura", "index": 2, "expected": "UnitAuraUpdateInfo", "received": "number"},
                ])
                self.assertEqual(report["payloadNilGUIDs"], [
                    {"event": "CANCEL_PLAYER_COUNTDOWN", "trigger": "engage", "index": 1}])
                self.assertNotIn("NAME_PLATE_UNIT_ADDED", report["payloadTypeUnchecked"])
                self.assertIn("CANCEL_PLAYER_COUNTDOWN", report["payloadTypeUnchecked"])

    def test_enum_evidence_requires_matching_build_and_numeric_census(self):
        rows = "bag\tBAG_UPDATE\t1\tstring\n"
        manifest = {"build": "1", "fieldKinds": {"BagIndex": "Enumeration"},
                    "events": {"BAG_UPDATE": {"required": 1, "payload": 1, "types": ["BagIndex"]}}}
        for build, values in (("2", {"Bank": -1}), ("1", {}), ("1", {"Bank": True})):
            with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)), \
                    mock.patch.object(cov.json, "load", side_effect=[
                        {"interface": 11509, "build": build, "enums": {"BagIndex": values}}, manifest]):
                report = cov.event_delivery("era", {"BAG_UPDATE": [1]})
            self.assertEqual(report["payloadTypeUnchecked"], ["BAG_UPDATE"])
            self.assertEqual(report["payloadTypeMismatches"], [])

    def test_earlier_event_manifest_has_no_type_evidence(self):
        rows = "roll\tCONFIRM_LOOT_ROLL\t3\tnumber,number,number\n"
        with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)), \
                mock.patch.object(cov.json, "load", side_effect=[
                    {"interface": 11509, "build": "1"},
                    {"build": "1", "events": {"CONFIRM_LOOT_ROLL": {"required": 3, "payload": 3}}}]):
            report = cov.event_delivery("era", {"CONFIRM_LOOT_ROLL": [1]})
        self.assertEqual(report["payloadTypeUnchecked"], ["CONFIRM_LOOT_ROLL"])
        self.assertEqual(report["payloadTypeMismatches"], [])

    def test_expansion_listener_range_checks_trial_and_ordinary_updates(self):
        event = "UPDATE_EXPANSION_LEVEL"
        rows = "".join(f"step{n}\t{event}\t{n}\n" for n in (3, 4, 5, 6))
        with mock.patch.object(cov.subprocess, "run", return_value=mock.Mock(stdout=rows)):
            for client in ("era", "forever"):
                report = cov.event_delivery(client, {event: [1]})
                self.assertEqual(report["payloadUnchecked"], [])
                self.assertEqual([r["received"] for r in report["payloadMismatches"]], [3, 6])
                self.assertIn(event, report["payloadReferences"])

    def test_finder_choices_follow_separate_gates_and_keep_shared_queries(self):
        lfd, lfr = "C_LFGInfo.IsLFDEnabled", "C_LFGInfo.IsLFREnabled"
        dungeon = {("api", name): lfd for name in ("GetLFDChoiceOrder", "DungeonAppearsInRandomLFD")}
        raid = {("api", name): lfr for name in ("GetLFRChoiceOrder", "GetBestRFChoice")}
        names = set(dungeon) | set(raid) | {("cApi", lfd), ("cApi", lfr)}
        names.update(("api", name) for name in (
            "GetLFDRoleRestrictions", "GetLFDLockInfo", "RequestLFDPartyLockInfo", "RequestLFDPlayerLockInfo",
            "GetLFDChoiceEnabledState", "GetLFDChoiceCollapseState", "GetLFGRoleUpdate", "IsInLFDBattlefield",
            "GetBestFlexRaidChoice", "GetBestRFChoiceExtra", "GetLFGRoleUpdateMember", "JoinLFG", "SearchLFGJoin"))
        capture = {"build": "1", "match": {lfd: [False], lfr: [False]}}
        self.assertEqual(cov.deferred_features("1", names, capture), {**dungeon, **raid})
        self.assertEqual(cov.deferred_features("2", names, capture), {})
        capture["match"][lfd] = [True]
        self.assertEqual(cov.deferred_features("1", names, capture), raid)
        for observed in ([True], [None], [], [False, False], [0]):
            capture["match"][lfr] = observed
            self.assertEqual(cov.deferred_features("1", names, capture), {})
        capture["match"][lfr] = [False]
        capture["other"] = {lfr: [True]}
        self.assertEqual(cov.deferred_features("1", names, capture), {})

    def test_unavailable_vendor_keeps_tutorial_registration_and_shared_callbacks_active(self):
        gate = "C_PlayerInfo.IsTradingPostAvailable"
        prefix = "Class_PerksProgramFreezeItemWatcher.__instanceDict."
        hidden = {("tableMethods", prefix + k): gate for k in ("OnProductFrozen", "OnPerkProgramFrameShow", "ShowHelpTip")}
        names = set(hidden) | {("api", "AddPerksProgramTutorials"), ("tableMethods", prefix + "StartWatching"),
                               ("tableMethods", prefix + "StopWatching"), ("tableMethods", prefix + "OnInitialize"),
                               ("tableMethods", "Class_PerksProgramActivitiesOpenWatcher.__instanceDict.OnEncounterJournalTabOpened")}
        capture = {"build": "1", "match": {gate: [False]}}
        self.assertEqual(cov.deferred_features("1", names, capture), hidden)
        events = ["PERKS_PROGRAM_CURRENCY_REFRESH", "CURRENCY_DISPLAY_UPDATE", "PERKS_ACTIVITIES_TRACKED_UPDATED"]
        self.assertEqual(cov.event_gaps("1", events, capture, {})["active"], events[1:])
        self.assertEqual(cov.event_gaps("2", events, capture, {})["active"], events)
        capture["match"][gate] = [True]
        self.assertEqual(cov.event_gaps("1", events, capture, {})["active"], events)
        self.assertEqual(cov.deferred_features("1", names, capture), {})

    def test_gap_work_keeps_unverified_empty_bodies_and_unknowns_open(self):
        gaps = {"clientHook": {"api": 2, "tableMethods": 3},
                "emptyBlizzardLua": {"tableMethods": 4}, "stub": {"api": 7},
                "defaulted": {"widgetMethods": 1}, "unknown": {"api": 2}}
        self.assertEqual(cov.gap_work(gaps), {"confirmedHooks": 5, "verifiedStockErrors": 0, "verifiedAfterLoad": 0, "reviewEmpty": 4,
                                              "otherGaps": 10, "unresolved": 14})
        self.assertEqual(cov.gap_work({})["unresolved"], 0)

    def test_only_verified_empty_startup_providers_leave_the_review_queue(self):
        key = ("api", "MacroFrame_SaveMacro")
        other = ("api", "Other")
        classes = dict.fromkeys([key, other], ("defaulted", "blizzard-ui (nothing)"))
        verified = {key: "Blizzard_MacroUI -> EditMacro"}
        def work():
            return cov.gap_work(cov.active_gaps(classes, classes, {}, verified))
        self.assertEqual(work(), {"confirmedHooks": 0, "verifiedStockErrors": 0, "verifiedAfterLoad": 1,
                                  "reviewEmpty": 1, "otherGaps": 0, "unresolved": 1})
        self.assertEqual(classes[key], ("defaulted", "blizzard-ui (nothing)"))
        classes[key] = ("stub", "census name")
        self.assertEqual(work()["unresolved"], 2)
        classes[key] = ("defaulted", "fake_typed.lua (nothing)")
        self.assertEqual(work()["unresolved"], 2)
        self.assertEqual(cov.active_gaps(classes, classes, {key}, verified),
                         {"emptyBlizzardLua": {"api": 1}})

    def test_reproduced_stock_failures_stay_separate_from_missing_dependencies(self):
        classes = {("tableMethods", "A.OnLoad"): ("defaulted", "verified stock error: ModelSceneControlButtonMixin.OnLoad"),
                   ("tableMethods", "B.OnLoad"): ("defaulted", "missing dependency: ModelSceneControlButtonMixin.OnLoad")}
        work = cov.gap_work(cov.active_gaps(classes, classes, {}))
        self.assertEqual(work["verifiedStockErrors"], 1)
        self.assertEqual(work["unresolved"], 1)

    def test_active_gaps_keep_empty_sources_separate_from_defaults(self):
        classes = {("api", "Hook"): ("defaulted", "client hook (nothing)"),
                   ("tableMethods", "M.Empty"): ("defaulted", "blizzard-ui (nothing)"),
                   ("api", "Default"): ("defaulted", "fake_typed.lua (nothing)"),
                   ("api", "Stub"): ("stub", "census name"),
                   ("api", "Off"): ("stub", "census name"),
                   ("api", "Real"): ("modeled", "Blizzard UI Lua"),
                   ("api", "Value"): ("measured", "census")}
        inventory = set(classes) | {("widgetMethods", "Unknown")}
        self.assertEqual(cov.active_gaps(inventory, classes, {("api", "Off")}),
                         {"clientHook": {"api": 1}, "emptyBlizzardLua": {"tableMethods": 1},
                          "defaulted": {"api": 1}, "stub": {"api": 1}, "unknown": {"widgetMethods": 1}})

    def test_disabled_guild_actions_keep_roster_queries_and_bank_reads(self):
        trade = "C_TradeSkillUI.IsGuildTradeSkillsEnabled"
        bank = "C_GuildBank.IsGuildBankEnabled"
        actions = {("api", name): trade for name in (
            "CollapseGuildTradeSkillHeader", "ExpandGuildTradeSkillHeader", "SortGuildTradeSkill",
            "SetGuildTradeSkillCategoryFilter", "SetGuildTradeSkillItemNameFilter", "ViewGuildRecipes")}
        buy = ("api", "BuyGuildBankTab")
        names = set(actions) | {buy, ("cApi", trade), ("cApi", bank), ("api", "CanViewGuildRecipes"),
                                ("api", "GetGuildTradeSkillInfo"), ("api", "GetNumGuildTradeSkill"),
                                ("api", "QueryGuildRecipes"), ("api", "GetGuildBankBonusDepositMoney"),
                                ("tableMethods", "StaticPopupDialogs.CONFIRM_BUY_GUILDBANK_TAB.OnShow")}
        capture = {"build": "1", "match": {trade: [False], bank: [True]}}
        self.assertEqual(cov.deferred_features("1", names, capture), actions)
        capture["match"][bank] = [False]
        self.assertEqual(cov.deferred_features("1", names, capture), {**actions, buy: bank})

    def test_scope_requires_unambiguous_build_matched_false(self):
        gate = "C_GuildBank.IsGuildBankEnabled"
        key = ("api", "GuildBankTabPermissionsTab_OnClick")
        names = {key, ("cApi", gate), ("widgetMethods", key[1]), ("api", key[1] + "Other")}
        capture = {"build": "1", "value": {gate: [False]}}
        self.assertEqual(cov.deferred_features("1", names, capture), {key: gate})
        self.assertFalse(cov.deferred_features("2", names, capture))
        self.assertFalse(cov.deferred_features("1", names, dict(capture, match={gate: [True]})))
        for value in ([0], [True], ["false"], [False, False], [], None):
            self.assertFalse(cov.deferred_features("1", names, dict(capture, value={gate: value})))

    def test_disabled_club_finder_only_defers_the_listing_button(self):
        gate = "C_ClubFinder.IsEnabled"
        prefix = "StaticPopupDialogs.ADD_GUILDMEMBER_WITH_FINDER_LINK."
        keys = {("tableMethods", prefix + name) for name in ("OnAccept", "OnExtraButton", "autoCompleteSource")}
        capture = {"build": "1", "match": {gate: [False]}}
        self.assertEqual(cov.deferred_features("1", keys, capture), {("tableMethods", prefix + "OnExtraButton"): gate})
        self.assertFalse(cov.deferred_features("2", keys, capture))

    def test_scope_preserves_classes_and_shared_calls(self):
        ui = ("tableMethods", "ClubFinderSearchButtonMixin.OnClick")
        shared = ("cApi", "C_ClubFinder.IsEnabled")
        classes = {ui: ("stub", "census"), shared: ("measured", "probe")}
        checks = {("tableMethods", "ClubFinderSearchButtonMixin." + method)
                  for method in ("OnLoad", "OnHide", "OnEvent", "ShouldBeEnabled", "UpdateEnabledState")}
        self.assertFalse(cov.deferred_features("1", checks, {"build": "1", "match": {shared[1]: [False]}}))
        deferred = cov.deferred_features("1", classes, {"build": "1", "match": {shared[1]: [False]}})
        self.assertEqual(deferred, {ui: shared[1]})
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "inventory.csv")
            totals = cov.write_inventory(path, {"client": "era", "build": "1"}, classes, classes, {}, deferred)
            with open(path, newline="") as f:
                rows = {row["name"]: row for row in csv.DictReader(f)}
        self.assertEqual(totals, {"calls": {"measured": 1}, "tableMethods": {"stub": 1}})
        self.assertEqual(rows[ui[1]]["deferredBy"], shared[1])
        self.assertEqual(rows[shared[1]]["deferredBy"], "")
        self.assertEqual(rows[ui[1]]["class"], "stub")


    def test_revision_evidence_separates_client_presence_live_result_and_provider(self):
        gate = ("cApi", "C_PlayerInfo.CanPlayerEnterChromieTime")
        unit = ("api", "UnitChromieTimeID")
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "revision-evidence.csv")
            for client, build in (("era", "1"), ("forever", "2")):
                rows = {gate: ("modeled", "fixture"), unit: ("modeled", "fixture")} if client == "forever" else {}
                cov.write_inventory(os.path.join(d, client + "-inventory.csv"), {"client": client, "build": build},
                                    rows, rows, {}, {})
            captures = {"era": ("1", {"build": "1", "both_missing": {gate[1]: "missing"}}),
                        "forever": ("2", {"build": "2", "value": {gate[1]: [True]}})}
            cov.write_revision_evidence(d, captures)
            with open(path, newline="") as f:
                rows = {row["name"]: row for row in csv.DictReader(f)}
            self.assertEqual(rows[gate[1]]["eraCensus"], "absent")
            self.assertEqual(rows[gate[1]]["eraProbe"], "both_missing")
            self.assertEqual(rows[gate[1]]["foreverBuild"], "2")
            self.assertEqual(rows[gate[1]]["foreverLive"], "[true]")
            self.assertEqual(rows[gate[1]]["foreverProbe"], "value")
            self.assertEqual(rows[unit[1]]["foreverClass"], "modeled")
            self.assertEqual(rows[unit[1]]["foreverProbe"], "unobserved")
            captures["forever"][1]["build"] = "old"
            cov.write_revision_evidence(d, captures)
            with open(path, newline="") as f:
                rows = {row["name"]: row for row in csv.DictReader(f)}
            self.assertEqual(rows[gate[1]]["foreverLive"], "")
            self.assertEqual(rows[gate[1]]["foreverProbe"], "build-mismatch")

    def test_inventory_losses_cannot_cancel_out(self):
        before = {("api", "A"): "modeled", ("api", "B"): "stub", ("tableMethods", "T.F"): "measured",
                  ("widgetMethods", "Click"): "defaulted", ("api", "Gone"): "stub"}
        after = {("api", "A"): "stub", ("api", "B"): "modeled", ("tableMethods", "T.F"): "defaulted",
                 ("widgetMethods", "Click"): "missing", ("api", "New"): "unknown"}
        self.assertEqual(set(cov.inventory_losses(before, after)), set(before) - {("api", "B")} | {("api", "New")})
        self.assertFalse(cov.inventory_losses(before, {**before, ("api", "A"): "measured",
                                                       ("api", "New"): "stub"}))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_standalone_player_choice_checks_methods_after_load(self):
        self.assertFalse(cov.choice_inventory("era", cov.ROOT))
        choices = cov.choice_inventory("forever", cov.ROOT)
        self.assertEqual(len(choices), 262)
        rows = cov.standalone_inventory("forever", cov.ROOT)
        self.assertEqual(rows["tableMethods", "PlayerChoiceBaseOptionTemplateMixin.Setup"], "modeled")
        self.assertEqual(rows["tableMethods", "StaticPopupDialogs.CONFIRM_PLAYER_CHOICE.OnAccept"], "stub")
        self.assertEqual(rows["tableMethods", "PlayerChoiceFrameMixin.TryShow"], "stub")
        self.assertFalse(cov.inventory_losses(dict.fromkeys(choices, "stub"), rows))

    def test_inventory_guard_rejects_incomplete_probe(self):
        with mock.patch.object(cov, "probe", return_value={}), mock.patch.object(
                cov, "inventory_names", return_value={("api", "GetTime")}):
            with self.assertRaisesRegex(ValueError, "GetTime"):
                cov.standalone_inventory("era", cov.ROOT)

    def test_coverage_cli_prints_the_standard_summary(self):
        with tempfile.TemporaryDirectory() as d, mock.patch.object(cov, "load_env"), \
                mock.patch.object(cov, "probe", return_value={}), mock.patch("builtins.print") as output:
            path = os.path.join(d, "usage.json")
            with open(path, "w") as f:
                json.dump({"families": {"era": 2}, "usage": {}}, f)
            self.assertEqual(cov.main(["--client", "era", "--usage", path, "--out", d]), 0)
            self.assertTrue(any("era: 2 addon families" in call.args[0] for call in output.call_args_list if call.args))

    def test_coverage_probes_overlap_but_report_clients_in_requested_order(self):
        from threading import Barrier
        started = Barrier(2, timeout=3)
        def probe(client, names):
            started.wait()
            return {}
        with tempfile.TemporaryDirectory() as d, mock.patch.object(cov, "load_env"), \
                mock.patch.object(cov, "probe", side_effect=probe) as read, mock.patch("builtins.print") as output:
            path = os.path.join(d, "usage.json")
            with open(path, "w") as f:
                json.dump({"families": {}, "usage": {}}, f)
            args = ["--client", "forever", "--client", "era", "--usage", path, "--out", d]
            self.assertEqual(cov.main(args), 0)
            self.assertCountEqual([call.args[0] for call in read.call_args_list], ["era", "forever"])
            lines = [call.args[0].split(":")[0] for call in output.call_args_list
                     if call.args and ": release bar:" in call.args[0]]
            self.assertEqual(lines, ["forever", "era"])

    def test_inventory_guard_checks_both_clients_and_fails_on_one_loss(self):
        from threading import Barrier
        started = Barrier(2, timeout=3)
        good = {("api", "GetQuestReward"): "modeled"}
        bad = {("api", "GetQuestReward"): "defaulted"}
        def inventory(client, root):
            if root == "base":
                started.wait()
            return bad if client == "era" and root == cov.ROOT else good
        with mock.patch.object(cov, "standalone_inventory", side_effect=inventory) as read, \
                mock.patch("builtins.print") as output:
            self.assertEqual(cov.main(["--check-base", "base"]), 1)
            for client in ("era", "forever"):
                self.assertEqual([c.args[1] for c in read.call_args_list if c.args[0] == client], ["base", cov.ROOT])
            output.assert_any_call("  api GetQuestReward: modeled -> defaulted")

    def test_inventory_separates_table_calls_and_optional_hooks_without_granting_credit(self):
        names = {("api", "Old"), ("tableMethods", "table.freeze"), ("tableMethods", "Util.Run")}
        usage = {"tableCalls": {"table.freeze": [2, 1, 1]}, "hookCandidates": {"Old": [1, 1, 0]}}
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "coverage.csv")
            totals = cov.write_inventory(path, {"client": "era", "build": "test"}, names, {}, usage)
            with open(path, newline="") as f:
                rows = {r["name"]: r for r in csv.DictReader(f)}
        self.assertEqual(rows["table.freeze"]["addonFamilies"], "2")
        self.assertEqual(rows["Util.Run"]["addonFamilies"], "")
        self.assertEqual(rows["Old"]["addonFamilies"], "0")
        self.assertEqual(rows["Old"]["hookCandidateFamilies"], "1")
        self.assertEqual(totals["tableMethods"], {"unknown": 2})

    def test_inventory_keeps_unknown_answers_and_separates_table_counts(self):
        names = {("api", "Idle"), ("widgetMethods", "Show"), ("tableMethods", "Util.Run")}
        classes = {("api", "Idle"): ("stub", "census"), ("widgetMethods", "Show"): ("modeled", "widget")}
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "inventory.csv")
            totals = cov.write_inventory(path, {"client": "era", "build": "test"}, names, classes,
                                         {"widgetMethods": {"Show": [4]}})
            with open(path, newline="", encoding="utf-8") as f:
                rows = {row["name"]: row for row in csv.DictReader(f)}
        self.assertEqual(totals, {"calls": {"stub": 1, "modeled": 1}, "tableMethods": {"unknown": 1}})
        self.assertEqual(rows["Show"]["addonFamilies"], "4")
        self.assertEqual(rows["Idle"]["addonFamilies"], "0")
        self.assertEqual(rows["Util.Run"]["addonFamilies"], "")
        self.assertEqual(rows["Util.Run"]["source"], "no probe result")

    def test_model_scope_is_client_and_provider_specific_without_promoting_live_evidence(self):
        captures = {"era": ("1", {"build": "1"}), "forever": ("2", {"build": "2"})}
        classes = {("api", name): ("modeled", "character-state") for name in
                   ("JoinLFG", "NeutralPlayerSelectFaction", "Other")}
        arrow = ("cApi", "C_ArrowCalloutManager.AcknowledgeCallout")
        classes[arrow] = ("modeled", "capi-state")
        classes["api", "JoinSingleLFG"] = ("modeled", "Blizzard UI Lua")
        classes["api", "SearchLFGJoin"] = ("stub", "character-state")
        classes["widgetMethods", "JoinLFG"] = ("modeled", "character-state")
        with tempfile.TemporaryDirectory() as d:
            for client, (build, _) in captures.items():
                scopes = {}
                totals = cov.write_inventory(os.path.join(d, client + "-inventory.csv"),
                    {"client": client, "build": build}, classes, classes, {}, {arrow: "gate"}, scopes)
                self.assertEqual(totals["calls"], {"modeled": 6, "stub": 1})
                label = "request-only" if client == "era" else "simulated-outcome"
                self.assertEqual(scopes, {"active": {label: 2}, "deferred": {"request-only": 1}})
            cov.write_revision_evidence(d, captures)
            with open(os.path.join(d, "revision-evidence.csv")) as stream:
                rows = {(r["category"], r["name"]): r for r in csv.DictReader(stream)}
            for key, row in rows.items():
                self.assertEqual(row["eraProbe"], "unobserved")
                self.assertEqual(row["foreverLive"], "")
                labels = (row["eraModelScope"], row["foreverModelScope"])
                if key == arrow:
                    self.assertEqual(labels, ("request-only", "request-only"))
                elif key in {("api", "JoinLFG"), ("api", "NeutralPlayerSelectFaction")}:
                    self.assertEqual(labels, ("request-only", "simulated-outcome"))
                else:
                    self.assertEqual(labels, ("", ""))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_reviewed_scopes_match_installed_providers_once(self):
        for client in ("era", "forever"):
            expected = {}
            for target, provider, category, scope, names in cov.MODEL_SCOPES:
                if target in ("both", client):
                    for name in names.split():
                        key = (category, name)
                        self.assertNotIn(key, expected, (client, key))
                        expected[key] = ("modeled", provider)
            got = cov.probe(client, sorted(expected))
            for key, value in expected.items():
                self.assertEqual(tuple(got[key]), value, (client, key, got[key]))

    def test_inventory_keeps_unused_paths_and_deduplicates_widget_names(self):
        surface = {"functions": ["Idle"], "namespaces": {"C_X": ["Call"]},
                   "widgets": {"Frame": ["Show"], "Button": ["Show"]},
                   "tables": {"Util": {"Run": "function", "data": "table"}},
                   "nested": {"Colors.#1": {"Copy": "function"}}}
        self.assertEqual(cov.inventory_names(surface), {("api", "Idle"), ("cApi", "C_X.Call"),
                         ("widgetMethods", "Show"), ("tableMethods", "Util.Run"),
                         ("tableMethods", "Colors.#1.Copy")})


    def test_weighted_by_use(self):
        usage = {"api": {"A": [3, 3, 0], "B": [1, 1, 0]}, "events": {"E": [5, 5, 0]}}
        classes = {("api", "A"): ("modeled", ""), ("api", "B"): ("stub", ""), ("events", "E"): ("measured", "")}
        m = cov.measure(usage, "era", classes)
        self.assertEqual(m["categories"]["api"]["answered"], 0.75)
        self.assertEqual(m["headline"]["answered"], 0.75)  # events are not in the headline
        self.assertEqual(cov.uncovered(usage, classes, 5), [(1, "api", "B", "stub", "")])

    def test_classifier_failure_is_unanswered(self):
        usage = {"api": {"A": [1, 1, 0], "B": [1, 1, 0], "C": [2, 2, 0]}}
        classes = {("api", "A"): ("modeled", ""), ("api", "B"): ("error", "boom"), ("api", "C"): ("unknown", "")}
        m = cov.measure(usage, "era", classes)
        self.assertEqual(m["headline"]["weight"], 4)
        self.assertEqual(m["headline"]["answered"], 0.25)
        self.assertEqual(m["headline"]["classes"]["stub"], 3)
        self.assertEqual(m["unclassified"], 1)  # only the failure is a warning; an unknown name is a stub

    def test_three_shares(self):
        usage = {"api": {"A": [4, 4, 0], "B": [2, 2, 0], "C": [2, 2, 0], "D": [2, 2, 0]}}
        classes = {("api", "A"): ("modeled", "fake_blizzard.lua"), ("api", "B"): ("defaulted", "fake_defaults.lua"),
                   ("api", "C"): ("defaulted", "fake_defaults.lua (nothing)"), ("api", "D"): ("stub", "census name")}
        m = cov.measure(usage, "era", classes)
        self.assertEqual(m["calls"]["substantive"], 0.4)
        self.assertEqual(m["calls"]["defaultedOnly"], 0.2)
        self.assertEqual(m["calls"]["emptyOnPurpose"], 0.2)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_quest_template_aliases_keep_census_stub_status(self):
        keys = [("tableMethods", "QUEST_TEMPLATE_" + name + ".elements.#" + slot)
                for name, slot in (("DETAIL", "19"), ("LOG", "22"), ("MAP_DETAILS", "22"))]
        title = ("tableMethods", "QUEST_TEMPLATE_DETAIL.elements.#1")
        env = dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
        for client, slot in (("era", "34"), ("forever", "31")):
            rewards = [("tableMethods", "QUEST_TEMPLATE_" + name + ".elements.#" + index)
                       for name, index in (("DETAIL", "22"), ("LOG", slot), ("MAP_REWARDS", "1"), ("REWARD", "7"))]
            got = cov.probe(client, keys + rewards + [title], env=env)
            for key in rewards:
                self.assertEqual(tuple(got[key]), ("stub", "census name via QuestInfo_ShowRewards"))
            self.assertEqual(got[title][0], "modeled")
            if client == "era":
                for key in keys:
                    self.assertEqual(tuple(got[key]), ("stub", "census name via QuestInfo_ShowGroupSize"))
            else:
                self.assertEqual(got[keys[0]][0], "modeled")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_probe_counts_a_nothing_source_as_defaulted(self):
        got = cov.probe("forever", [("cApi", "C_DeathInfo.GetCorpseMapPosition"), ("api", "GetNumDisplayChannels"),
                                    ("api", "GetResSicknessDuration"), ("api", "BuyGuildBankTab"), ("api", "RunScript"),
                                    ("api", "ClearOutage"), ("api", "SetLootPortrait"), ("api", "MouseOverrideCinematicDisable"), ("api", "GetCurrentEnvironment"),
                                    ("api", "GetStatisticsCategoryList"), ("api", "settablesecurity")])
        self.assertEqual(got[("cApi", "C_DeathInfo.GetCorpseMapPosition")], ("modeled", "character-state"))
        self.assertEqual(got[("api", "GetResSicknessDuration")], ("modeled", "character-state"))
        self.assertEqual(got[("api", "BuyGuildBankTab")], ("modeled", "character-state"))
        self.assertEqual(got[("api", "RunScript")], ("modeled", "fake_final.lua"))
        self.assertEqual(got[("api", "ClearOutage")], ("modeled", "capi-state"))
        self.assertEqual(got[("api", "SetLootPortrait")], ("modeled", "character-state"))
        self.assertEqual(got[("api", "settablesecurity")], ("defaulted", "fake_typed.lua (nothing)"))
        self.assertEqual(got[("api", "MouseOverrideCinematicDisable")], ("modeled", "character-state"))
        self.assertEqual(got[("api", "GetCurrentEnvironment")], ("modeled", "fake_final.lua"))
        self.assertEqual(got[("api", "GetStatisticsCategoryList")], ("modeled", "fake_guildachievements.lua"))
        self.assertEqual(got[("api", "GetNumDisplayChannels")], ("modeled", "character-state"))


class ProbeTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_explicit_mock_does_not_change_installed_provider(self):
        key = ("api", "GetAchievementReward")
        with tempfile.TemporaryDirectory() as root:
            for folder in ("tests", "CheckThat"):
                os.symlink(os.path.join(cov.ROOT, folder), os.path.join(root, folder))
            recordings = os.path.join(root, "tools", "recordings")
            os.makedirs(recordings)
            for name in os.listdir(cov.HERE):
                if name != "recordings":
                    os.symlink(os.path.join(cov.HERE, name), os.path.join(root, "tools", name))
            before = cov.probe("era", [key], root=root)
            with open(os.path.join(recordings, "era.json"), "w") as f:
                json.dump({"calls": {"GetAchievementReward(1)": {"args": [1], "returns": [7], "n": 1}}}, f)
            self.assertEqual(cov.probe("era", [key], root=root), before)


    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_untagged_dialog_callbacks_distinguish_noop_from_action(self):
        keys = [("tableMethods", "StaticPopupDialogs.CONFIRM_GUILD_RENAME_REFUND." + k)
                for k in ("OnCancel", "OnAccept")]
        got = cov.probe("forever", keys)
        self.assertEqual(got[keys[0]][0], "defaulted")
        self.assertTrue(got[keys[0]][1].endswith("(nothing)"))
        self.assertEqual(got[keys[1]][0], "modeled")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_forbidden_template_and_ping_hook_evidence(self):
        ping = ("templates", "UnitPingIconFrameTemplate")
        control = ("templates", "CTUnknownTemplate")
        hook = ("tableMethods", "PingableType_UnitFrameMixin.UpdatePingAttributes")
        action = ("tableMethods", "PingableType_ActionButtonMixin.UpdatePingAttributes")
        got = cov.probe("forever", [ping, control, hook, action, ("tables", "PingableType_UnitFrameMixin")])
        self.assertEqual(tuple(got[ping]), ("modeled", "CreateFrame forbidden (CTProbe 1.60.1.71309)"))
        self.assertEqual(got[control][0], "missing")
        self.assertEqual(tuple(got[hook]), ("defaulted", "client hook (nothing)"))
        self.assertEqual(got[action][0], "modeled")
        self.assertEqual(got["tables", "PingableType_UnitFrameMixin"][0], "modeled")
        store = ("templates", "StoreButtonTemplate")
        got = cov.probe("era", [store, ping, ("api", "OpenDeathRecapUI")])
        self.assertEqual(tuple(got[store]), ("measured", "CreateFrame forbidden (CTProbe 1.15.9.71313)"))
        self.assertEqual(got[ping][0], "missing")
        self.assertEqual(tuple(got["api", "OpenDeathRecapUI"]), ("defaulted", "client hook (nothing)"))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_extension_hooks_and_chat_alias(self):
        for client in ("era", "forever"):
            hooks = [("tableMethods", key) for key in ("WorldQuestPinMixin.OnAcquired",
                     "IconSelectorPopupFrameTemplateMixin.Update")]
            alias = ("frames", "LAST_ACTIVE_CHAT_EDIT_BOX")
            got = cov.probe(client, hooks + [alias, ("frames", "AbsentChatWidget")])
            for key in hooks:
                self.assertEqual(tuple(got[key]), ("defaulted", "client hook (nothing)"), (client, key))
            self.assertEqual(tuple(got[alias]), ("modeled", "fake_chat.lua"))
            self.assertEqual(got["frames", "AbsentChatWidget"][0], "missing")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_legacy_base_distinguishes_empty_actions_from_implementations(self):
        with tempfile.TemporaryDirectory() as root:
            os.mkdir(os.path.join(root, "tests"))
            with open(os.path.join(root, "tests", "fake_blizzard.lua"), "w") as f:
                f.write("local function noop() end\nEmpty = noop\nReal = function() return 42 end\n"
                        "Control = {Blank = function(self, ...) end, Echo = function(v) return v end}\n"
                        "Other = {Read = Real}\n")
            with open(os.path.join(root, "tests", "harness.lua"), "w") as f:
                f.write("""
dofile("tests/fake_blizzard.lua")
local function empty() return {} end
return function() return nil, nil, nil, nil, {
    clientSurface = empty, uiSourceDir = empty, eventList = empty,
    stubClient = function() return {
    generated = {},
    installedFrom = { Empty = "fake_blizzard.lua", Real = "fake_blizzard.lua",
        ["Control.Blank"] = "fake_blizzard.lua", ["Control.Echo"] = "fake_blizzard.lua" },
        frames = { state9 = { Log = {"a"}, Act = {"a"} }, returns = { Log = {} } }
    } end,
    memberClass = function(frames, name)
        return (frames.state9[name] or name == "Act") and "modeled" or "defaulted"
    end
} end
""")
            keys = [("api", "Empty"), ("api", "Real"), ("widgetMethods", "Log"), ("widgetMethods", "Act")]
            controls = [("tableMethods", "Control.Blank"), ("tableMethods", "Control.Echo"), ("tables", "Control")]
            got = cov.probe("era", keys + controls + [("tables", "Other")], root=root)
            self.assertEqual([got[k][0] for k in controls], ["defaulted", "modeled", "partial"])
            report = cov.measure({"tables": {"Control": [6], "Other": [6]}}, "era", got)
            self.assertEqual(report["categories"]["tables"]["answered"], 0.5)
            self.assertEqual([got[k][0] for k in keys], ["defaulted", "modeled", "defaulted", "modeled"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    @mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
    def test_hook_target_is_not_behavior(self):
        for client in ("era", "forever"):
            keys = [("api", "ContainerFrameItemButton_OnClick"), ("hooks", "ContainerFrameItemButton_OnClick"),
                    ("api", "SetItemRef"), ("api", "GameTooltip_ShowCompareItem"), ("api", "DevTools_Dump"),
                    ("api", "RegisterUnitWatch"),
                    ("api", "CursorUpdate"), ("tables", "Settings"),
                    ("tableMethods", "StaticPopupDialogs.GENERIC_INPUT_BOX.OnShow")]
            template = ("templates", "CustomAuraContainerTemplate")
            items = [("tables", "Item"), ("tables", "ItemMixin"), ("tableMethods", "Item.CreateFromItemLocation")]
            controls = [("tables", name) for name in ("Menu", "MenuUtil", "MenuVariants", "MenuTemplates",
                        "ScrollUtil", "MinimalSliderWithSteppersMixin", "InputUtil", "AnchorUtil", "NineSliceUtil",
                        "GridLayoutUtil", "EditModeMagnetismManager", "ButtonStateBehaviorMixin", "FlyoutButtonMixin",
                        "DefaultTooltipMixin", "MenuStyle2Mixin", "SmoothStatusBarMixin", "TextStatusBarMixin",
                        "PlayerMovementFrameFader", "CurrencyContainerUtil")]
            maps = [("tableMethods", "MapCanvasDataProviderMixin.OnShow"), ("tableMethods", "MapCanvasPinMixin.OnReleased"),
                    ("tableMethods", "MapUtil.MapHasEmissaries"), ("tables", "MapCanvasDataProviderMixin")]
            button_hook = ("tableMethods", "ButtonStateBehaviorMixin.OnButtonStateChanged")
            empty = [("api", "ChatEdit_CustomTabPressed"), ("tableMethods", "NamePlateUnitFrameMixin.UpdatePrivateAuras")]
            empty.extend(("tableMethods", key) for key in (
                "CameraBaseMixin.OnAdded", "OrbitCameraMixin.OnRemoved",
                "NoZoomModelSceneMixin.OnMouseWheel", "NoCameraControlModelSceneMixin.OnMouseWheel"))
            if client == "forever":
                empty.append(("tableMethods", "ModelFrameMixin.PostMouseDown"))
            empty.extend(("tableMethods", "Gossip" + stem + "Mixin." + hook)
                         for stem in ("SharedTitleButton", "SharedQuestButton", "SharedActiveQuestButton",
                                      "SharedAvailableQuestButton", "ActiveQuestButton", "AvailableQuestButton")
                         for hook in ("OnEnter", "OnLeave"))
            if client == "forever":
                empty.append(("tableMethods", "GameEvent.HandleUpdateBattlefieldStatus"))
            script = ("api", "SetTableSecurityOption" if client == "era" else "settablesecurity")
            broken = [("tableMethods", name + ".OnLoad") for name in
                      ("ModelSceneResetButtonMixin", "ModelScenelRotateButtonMixin")]
            forbidden = ("hooks", "Mixin")
            denied = ("hooks", "C_RestrictedActions.CheckAllowProtectedFunctions")
            allowed = ("hooks", "C_Timer.After")
            got = cov.probe(client, keys + [template, button_hook, script, forbidden, denied, allowed] + items + controls + maps + empty + broken)
            self.assertEqual(tuple(got[denied]), ("missing", "SecureHooksAllowed=false"))
            self.assertEqual(got[allowed][0], "modeled")
            self.assertEqual(tuple(got[forbidden]), ("missing", "SecureHooksAllowed=false"))
            for key in broken:
                self.assertEqual(tuple(got[key]), ("defaulted", "missing dependency: ModelSceneControlButtonMixin.OnLoad"))
            for key in empty:
                self.assertEqual(tuple(got[key]), ("defaulted", "client hook (nothing)"), (client, key))
            self.assertEqual(tuple(got[script]), ("defaulted", "fake_typed.lua (nothing)"))
            self.assertEqual(tuple(got[button_hook]), ("defaulted", "client hook (nothing)"))
            branch = "defaulted" if client == "era" else "modeled"
            self.assertEqual([got[k][0] for k in maps], ["defaulted", branch, branch, "modeled"])
            for key in controls:
                self.assertEqual(got[key][0], "modeled", (client, key))
            self.assertEqual([got[k][0] for k in items], ["modeled"] * 3)
            self.assertEqual([got[k][0] for k in keys], ["defaulted"] + ["modeled"] * 8)
            if client == "forever":
                self.assertEqual(tuple(got[template]), ("modeled", "fake_aura_container.lua"))
            else:
                self.assertEqual(got[template][0], "missing")
            self.assertEqual(got[keys[-1]][1], "fake_popup.lua")


    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_widget_actions_need_observable_behavior(self):
        keys = [("widgetMethods", name) for name in ("AdvanceTime", "GetRaisedFrameLevel", "RefreshCamera",
            "TransformCameraSpaceToModelSpace", "Project3DPointTo2D", "Raise", "MakeCurrentCameraCustom")]
        for client in ("era", "forever"):
            phases = [("widgetMethods", name) for name in ("MouseDown", "MouseUp", "FocusEnter", "FocusExit")]
            shared = [("widgetMethods", name) for name in ("Intersects", "CollapsesLayout", "AbortDrag", "InterceptStartDrag", "ReplaceIconTexture")]
            got = cov.probe(client, keys + phases + shared)
            for method in shared:
                self.assertEqual(got[method][0], "modeled", (client, method, got[method]))
            for phase in phases:
                self.assertEqual(got[phase][0] == "modeled", client == "forever", (client, phase, got[phase]))
            self.assertEqual([tuple(got[key]) for key in keys], [
                ("modeled", "widget"), ("measured" if client == "era" else "modeled", "CTProbe W23 idle widget"),
            ] + [("modeled", "widget")] * 5)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_generic_widget_action_alone_never_counts_as_behavior(self):
        # Simulate an older harness that credits a generated setter until the
        # probe asks the same question with the generated definitions removed.
        key = ("widgetMethods", "OnlyRecorded")
        with tempfile.TemporaryDirectory() as root:
            os.mkdir(os.path.join(root, "tests"))
            with open(os.path.join(root, "tests", "harness.lua"), "w") as f:
                f.write("""
local H = {}
function H.clientSurface() return {} end
function H.eventList() return {} end
function H.uiSourceDir() end
function H.stubClient()
    return { generated = {}, frames = { state9 = { OnlyRecorded = {"a"} }, returns = { OnlyRecorded = {} } } }
end
function H.memberClass(frames, name) return frames.state9[name] and "modeled" or "defaulted" end
return function() return nil, nil, nil, nil, H end
""")
            self.assertEqual(cov.probe("era", [key], root=root)[key], ("defaulted", "widget action (nothing)"))


    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_global_value_cannot_replace_callable(self):
        key = ("api", "UIParent")
        self.assertEqual(cov.probe("era", [key])[key][0], "missing")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    @mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
    def test_inventory_checks_callable_members_numeric_keys_and_alert_callbacks(self):
        names = ["BAG_ITEM_QUALITY_COLORS.#1.GenerateHexColor", "BAG_ITEM_QUALITY_COLORS.#1.r",
                 "InputUtil.GetCursorPosition", "InputUtil.NoSuchFunction",
                 "AchievementAlertSystem.GetNumQueuedAlerts", "AchievementAlertSystem.setUpFunction"]
        panels = ["ToggleBag", "ToggleCharacter", "ToggleFriendsFrame", "ToggleQuestLog",
                  "SelectGossipOption", "SetUIPanelAttribute", "ContainerFrameItemButton_OnClick"]
        for client in ("era", "forever"):
            with open(os.path.join(cov.HERE, "clients", client + ".json"), encoding="utf-8") as f:
                surface = json.load(f)
            systems = [name for name, fields in surface["fields"].items()
                       if "maxAlerts" in fields and name.endswith(("AlertSystem", "AlertFrameSystem"))]
            self.assertEqual(len(systems), 26 if client == "era" else 34)
            callbacks = [("tableMethods", system + "." + method)
                         for system in systems for method in ("setUpFunction", "alertFramePool.private")]
            callbacks += [("tableMethods", system + ".coalesceFunction")
                          for system in ("WorldQuestCompleteAlertSystem", "InvasionAlertSystem")]
            derived = [("tableMethods", key) for key in ("BaseMapPoiPinMixin.SetPosition",
                       "BaseMapPoiPinMixin.OnLoad", "ZoneLabelDataProviderMixin.OnAdded")]
            got = cov.probe(client, [("tableMethods", name) for name in names] +
                            [("api", name) for name in panels] + callbacks + derived)
            self.assertEqual(tuple(got[derived[0]]), ("modeled", "fake_blizzard.lua via MapCanvasPinMixin.SetPosition"))
            for key in derived[1:]:
                self.assertNotIn("via MapCanvas", got[key][1])
            for key in callbacks:
                self.assertEqual(got[key][0], "modeled", (client, key, got[key]))
            self.assertEqual([got["tableMethods", name][0] for name in names],
                             ["modeled", "missing", "modeled", "missing", "modeled", "modeled"])
            self.assertEqual([got["api", name][0] for name in panels], ["modeled"] * 6 + ["defaulted"])


    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    @mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
    def test_event_delivery_uses_addon_observations_and_counts_each_name_once(self):
        usage = {"PLAYER_LOGIN": [5], "BAG_UPDATE": [3], "PLAYER_REGEN_ENABLED": [2],
                 "UNIT_SPELLCAST_SUCCEEDED": [1], "UNIT_SPELLCAST_INTERRUPTED": [1],
                 "UNIT_SPELLCAST_FAILED": [1], "UNOBSERVED_EVENT": [1], "NO_SUCH_EVENT": [0],
                 "QUEST_WATCH_LIST_CHANGED": [4], "PLAYER_XP_UPDATE": [1], "QUEST_TURNED_IN": [1], "PLAYER_LEVEL_UP": [1]}
        actions = {"GET_ITEM_INFO_RECEIVED": ["item-info"], "ITEM_DATA_LOAD_RESULT": ["item-load"],
                   "FORBIDDEN_NAME_PLATE_CREATED": ["restricted-plate"],
                   "FORBIDDEN_NAME_PLATE_UNIT_ADDED": ["restricted-plate"], "FORBIDDEN_NAME_PLATE_UNIT_REMOVED": ["restricted-plate"],
                   "AZERITE_ITEM_EXPERIENCE_CHANGED": ["heart-progress"], "AZERITE_ITEM_POWER_LEVEL_CHANGED": ["heart-progress"],
                   "AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED": ["select-power"],
                   "AZERITE_ESSENCE_UPDATE": ["activate-essence", "unlock-essence"],
                   "AZERITE_ESSENCE_MILESTONE_UNLOCKED": ["unlock-essence"], "AZERITE_ESSENCE_ACTIVATED": ["activate-essence"],
                   "SPELL_PUSHED_TO_ACTIONBAR": ["learn-spell"],
                   "ADDON_ACTION_BLOCKED": ["combat"],
                   "DAMAGE_METER_CURRENT_SESSION_UPDATED": ["meter-session"],
                   "DAMAGE_METER_COMBAT_SESSION_UPDATED": ["meter-session"], "DAMAGE_METER_RESET": ["meter-reset"],
                   "PET_BATTLE_OPENING_START": ["pet-opening"], "PET_BATTLE_OPENING_DONE": ["pet-ready"],
                   "PET_BATTLE_PET_CHANGED": ["pet-round"], "PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE": ["pet-round"],
                   "PET_BATTLE_OVER": ["pet-finish"], "PET_BATTLE_CLOSE": ["pet-close"],
                   "BARBER_SHOP_OPEN": ["barber-visit"], "BARBER_SHOP_CLOSE": ["barber-cancel"],
                   "AURA_DATA_PROVIDER_SWITCH": ["aura-edit", "aura-reset"],
                   "PLAYER_UPDATE_RESTING": ["leave-inn"], "UPDATE_EXHAUSTION": ["leave-inn"],
                   "TAXIMAP_OPENED": ["flight-master"], "TAXIMAP_CLOSED": ["flight"],
                   "PLAYER_CONTROL_LOST": ["flight"], "PLAYER_CONTROL_GAINED": ["landing"],
                   "MERCHANT_SHOW": ["merchant"], "UNIT_STATS": ["stats"], "UNIT_ATTACK_SPEED": ["stats"],
                   "COMBAT_RATING_UPDATE": ["stats"], "PARTY_MEMBER_DISABLE": ["disconnect"],
                   "PARTY_MEMBER_ENABLE": ["reconnect"], "PARTY_LEADER_CHANGED": ["promote"],
                   "UNIT_SPELLCAST_SENT": ["instant-cast"],
                   "LEARNED_SPELL_IN_SKILL_LINE": ["learn-spell"], "SPELL_UPDATE_USABLE": ["spell-usability"],
                   "UPDATE_SHAPESHIFT_FORMS": ["character", "death"],
                   "RAID_TARGET_UPDATE": ["clear-raid-marker", "place-raid-marker", "units"],
                   "GLOBAL_MOUSE_DOWN": ["click", "delete-request"], "GLOBAL_MOUSE_UP": ["click", "delete-request"], "MINIMAP_UPDATE_TRACKING": ["track"],
                   "LOSS_OF_CONTROL_ADDED": ["stun"], "LOSS_OF_CONTROL_UPDATE": ["stun", "stun-end"],
                   "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW": ["proc"], "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE": ["proc-end"],
                   "SPELL_ACTIVATION_OVERLAY_SHOW": ["proc"], "SPELL_ACTIVATION_OVERLAY_HIDE": ["proc-end"],
                   "ADDON_RESTRICTION_STATE_CHANGED": ["restrict", "unrestrict"],
                   "INCOMING_SUMMON_CHANGED": ["summon", "summon-end"],
                   "MINIMAP_UPDATE_ZOOM": ["zoom"],
                   "BANKFRAME_OPENED": ["open-personal-bank"], "BANKFRAME_CLOSED": ["close-personal-bank"],
                   "ITEM_TEXT_BEGIN": ["read"], "ITEM_TEXT_READY": ["next-page", "translated"], "ITEM_TEXT_CLOSED": ["close-book"],
                   "ITEM_UNLOCKED": ["return-item", "withdraw-bank"], "INVENTORY_SEARCH_UPDATE": ["bag-search"],
                   "BAG_SLOT_FLAGS_UPDATED": ["bag-filter"], "MERCHANT_UPDATE": ["sell"],
                   "UPDATE_INVENTORY_DURABILITY": ["repair"], "LOOT_BIND_CONFIRM": ["loot-slot"],
                   "LOOT_SLOT_CLEARED": ["confirm-loot"], "LOOT_CLOSED": ["close-loot"],
                   "CONFIRM_LOOT_ROLL": ["roll-need"], "CANCEL_LOOT_ROLL": ["confirm-roll"],
                   "PARTY_LOOT_METHOD_CHANGED": ["loot-threshold"],
                   "CHAT_MSG_SYSTEM": ["random-roll", "system-message"], "PLAYER_ROLES_ASSIGNED": ["role"],
                   "ROLE_POLL_BEGIN": ["role-poll"], "READY_CHECK": ["incoming-ready", "ready"],
                   "ACTIONBAR_PAGE_CHANGED": ["bar"], "PLAYER_ALIVE": ["release"],
                   "QUEST_DETAIL": ["offer"], "QUEST_ACCEPTED": ["accept"],
                   "UI_ERROR_MESSAGE": ["dead-error", "purchase"], "MERCHANT_CLOSED": ["close-merchant"],
                   "PLAYER_DIFFICULTY_CHANGED": ["difficulty"], "CURSOR_CHANGED": ["cancel-delete", "clear-pet", "drag-action", "drag-pet", "drop-action", "mail-confirm", "mail-pickup", "pickup", "pickup-bank", "pickup-for-delete", "pickup-gem", "preview-gem", "return-item", "transfer", "withdraw-bank"],
                   "UNIT_AURA": ["incoming-power-timer", "power-timer-expiry", "units"], "UNIT_SPELLCAST_CHANNEL_STOP": ["channel"],
                   "GUILD_ROSTER_UPDATE": ["add-rank", "guild", "guild-leader", "incoming-guild-catalog", "incoming-guild-reset", "leave-guild"], "GOSSIP_CLOSED": ["gossip"],
                   # Initial player snapshot, energy change and restoration of the default power type.
                   "UNIT_POWER_UPDATE": ["expansion-before", "questgiver", "units"],
                   "START_AUTOREPEAT_SPELL": ["auto-start"], "STOP_AUTOREPEAT_SPELL": ["auto-stop"],
                   "CINEMATIC_START": ["cinematic-start"], "CINEMATIC_STOP": ["cinematic-stop"],
                   "UPDATE_INSTANCE_INFO": ["raid-info"], "CALENDAR_UPDATE_PENDING_INVITES": ["calendar-response"],
                   "CALENDAR_UPDATE_GUILD_EVENTS": ["guild-news-calendar"],
                   "CALENDAR_UPDATE_EVENT_LIST": ["calendar", "calendar-add", "calendar-remove", "calendar-response", "calendar-update"],
                   "TRADE_SKILL_CLOSE": ["close-profession"], "TRADE_SHOW": ["open-trade"], "TRADE_CLOSED": ["close-trade"],
                   "TRAINER_SHOW": ["trainer"], "TRAINER_UPDATE": ["learn-skill"], "TRAINER_CLOSED": ["close-trainer"],
                   "AUCTION_HOUSE_SHOW": ["auction-open"], "AUCTION_HOUSE_CLOSED": ["close-auction"],
                   "GUILD_MOTD": ["guild-motd"], "GUILD_PARTY_STATE_UPDATED": ["guild-party"],
                   "COMBAT_TEXT_UPDATE": ["stats"], "ACTIONBAR_UPDATE_STATE": ["start-attack", "stop-attack"],
                   "SPELL_RANGE_CHECK_UPDATE": ["attack-target", "comparison-target"], "PLAYER_TOTEM_UPDATE": ["place-totem"],
                   "UPDATE_MULTI_CAST_ACTIONBAR": ["place-totem"],
                   "PET_STABLE_UPDATE": ["swap-stable-pet"], "UPDATE_SUMMONPETS_ACTION": ["summon-companion"],
                   "UPDATE_POSSESS_BAR": ["cancel-possession"], "SPELL_DATA_LOAD_RESULT": ["spell-load"],
                   "UNIT_SPELLCAST_DELAYED": ["cast-delay"], "UNIT_SPELLCAST_CHANNEL_UPDATE": ["channel-delay"],
                   "UNIT_SPELLCAST_NOT_INTERRUPTIBLE": ["shield-cast"], "UNIT_SPELLCAST_INTERRUPTIBLE": ["unshield-cast"],
                   "UNIT_ABSORB_AMOUNT_CHANGED": ["questgiver", "units"],
                   "UNIT_HEAL_ABSORB_AMOUNT_CHANGED": ["questgiver", "units"],
                   "UNIT_HEAL_PREDICTION": ["questgiver", "units"], "PLAYER_DEAD": ["death"],
                   "UNIT_MANA": ["unit-status"], "UNIT_MAXPOWER": ["questgiver", "units"], "UNIT_POWER_FREQUENT": ["questgiver", "units"],
                   "UNIT_DISPLAYPOWER": ["questgiver", "units"], "UNIT_ENTERED_VEHICLE": ["character"],
                   "UNIT_EXITED_VEHICLE": ["vehicle-exit"], "UPDATE_SHAPESHIFT_FORM": ["form"],
                   "UNIT_NAME_UPDATE": ["pet-rename"], "PET_BAR_UPDATE": ["pet-attack", "pet-mode", "pet-stop", "pet-training"],
                   "NEW_MOUNT_ADDED": ["mount-collection"], "PLAYER_MOUNT_DISPLAY_CHANGED": ["dismount", "mount"],
                   "GROUP_JOINED": ["accept-invite"], "READY_CHECK_CONFIRM": ["confirm-ready"],
                   "PARTY_INVITE_REQUEST": ["party-invite"], "PARTY_INVITE_CANCEL": ["cancel-invite"],
                   "EQUIPMENT_SETS_CHANGED": ["save-set"], "EQUIPMENT_SWAP_FINISHED": ["equip-set"],
                   "QUEST_REMOVED": ["abandon"], "PLAYER_INTERACTION_MANAGER_FRAME_HIDE": ["close-bank", "close-healer", "close-registrar"],
                   "ACTIVE_TALENT_GROUP_CHANGED": ["talent-group", "traits"],
                   "UNIT_FLAGS": ["pvp", "unit-status"], "PLAYER_SPECIALIZATION_CHANGED": ["specialization"],
                   "UNIT_CONNECTION": ["unit-status"], "UNIT_DIED": ["death"],
                   "UNIT_FACTION": ["unit-status"], "UNIT_CLASSIFICATION_CHANGED": ["unit-status"],
                   "UNIT_THREAT_LIST_UPDATE": ["questgiver", "units"],
                   "UNIT_THREAT_SITUATION_UPDATE": ["questgiver", "units"],
                   "ZONE_CHANGED_INDOORS": ["enter-building"], "PLAYER_UNGHOST": ["recover"],
                   "INSTANCE_ENCOUNTER_ENGAGE_UNIT": ["engage", "victory"],
                   "ENCOUNTER_START": ["engage"], "ENCOUNTER_END": ["victory"]}
        inbound = {"CHAT_MSG_" + name: ["incoming-chat"] for name in (
            "SAY", "YELL", "EMOTE", "WHISPER", "GUILD", "OFFICER", "CHANNEL", "PARTY", "PARTY_LEADER",
            "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER")}
        for kind in ("OPENING LOOT MONEY CURRENCY SKILL TRADESKILLS COMBAT_HONOR_GAIN COMBAT_FACTION_CHANGE COMBAT_XP_GAIN "
                     "COMBAT_MISC_INFO BG_SYSTEM_ALLIANCE BG_SYSTEM_HORDE BG_SYSTEM_NEUTRAL MONSTER_YELL MONSTER_SAY "
                     "MONSTER_EMOTE MONSTER_PARTY MONSTER_WHISPER RAID_BOSS_EMOTE RAID_BOSS_WHISPER TEXT_EMOTE "
                     "WHISPER_INFORM AFK DND BN_WHISPER BN_WHISPER_INFORM BN BN_INLINE_TOAST_ALERT "
                     "BN_INLINE_TOAST_BROADCAST COMMUNITIES_CHANNEL GUILD_ACHIEVEMENT ACHIEVEMENT VOICE_TEXT "
                     "FILTERED IGNORED PET_INFO RESTRICTED TARGETICONS BN_INLINE_TOAST_BROADCAST_INFORM "
                     "BN_WHISPER_PLAYER_OFFLINE").split():
            inbound["CHAT_MSG_" + kind] = ["incoming-chat"]
        for name in ("QUEST_BOSS_EMOTE", "CLEAR_BOSS_EMOTES", "CAUTIONARY_CHAT_MESSAGE"):
            inbound[name] = ["incoming-chat"]
        inbound["ENCHANT_SPELL_COMPLETED"] = ["incoming-item"]
        inbound["LUA_WARNING"] = ["incoming-diagnostic"]
        inbound["ADDON_ACTION_FORBIDDEN"] = ["incoming-diagnostic"]
        inbound["MINIMAP_PING"] = ["incoming-ping"]
        inbound["TRADE_REPLACE_ENCHANT"] = ["incoming-item"]
        inbound["NEW_HOUSING_ITEM_ACQUIRED"] = ["incoming-item"]
        actions.update(PLAYER_HOUSE_LIST_UPDATED=["housing-list"], TRACKED_HOUSE_CHANGED=["housing-track"],
                       HOUSE_LEVEL_FAVOR_UPDATED=["housing-favor"], HOUSE_PLOT_ENTERED=["housing-enter"],
                       HOUSE_PLOT_EXITED=["housing-leave"], HOUSE_EDITOR_MODE_CHANGED=["housing-edit", "housing-leave"])
        actions["TRAINER_DESCRIPTION_UPDATE"] = ["trainer-description"]
        actions["UNIT_FORM_CHANGED"] = ["form"]
        inbound["RAID_BOSS_EMOTE"] = ["incoming-chat"]
        inbound["RAID_BOSS_WHISPER"] = ["incoming-chat"]
        actions["UI_INFO_MESSAGE"] = ["quest-notice"]
        inbound["BN_CHAT_MSG_ADDON"] = ["incoming-addon"]
        inbound["CHAT_MSG_ADDON"] = ["incoming-addon"]
        inbound["CHAT_MSG_ADDON_LOGGED"] = ["incoming-addon"]
        actions["CHAT_MSG_CHANNEL_LIST"] = ["channel-list"]
        for kind in ("JOIN", "LEAVE", "NOTICE", "NOTICE_USER"):
            inbound["CHAT_MSG_CHANNEL_" + kind] = ["incoming-chat"]
        actions.update(
            TIME_PLAYED_MSG=["played"],
            SCREENSHOT_SUCCEEDED=["screenshot"],
            START_PLAYER_COUNTDOWN=["countdown"], CANCEL_PLAYER_COUNTDOWN=["engage"],
            PLAYER_ENTERING_BATTLEGROUND=["bg-entry"], START_TIMER=["bg-entry"], STOP_TIMER_OF_TYPE=["bg-start"],
            ARENA_OPPONENT_UPDATE=["arena", "battleground"],
            ARENA_COOLDOWNS_UPDATE=["arena", "battleground"],
            DUEL_REQUESTED=["duel"],
            DUEL_FINISHED=["duel-end", "hardcore-end"],
            DUEL_TO_THE_DEATH_REQUESTED=["hardcore-duel"], DISPLAY_EVENT_TOASTS=["toast"],
            CORPSE_IN_RANGE=["corpse-near"], CORPSE_OUT_OF_RANGE=["corpse-far"],
            BN_CONNECTED=["account-friends", "incoming-social-catalog"], BN_DISCONNECTED=["account-disconnect", "incoming-social-reset"],
            UPDATE_WEB_TICKET=["web-ticket"],
            ITEM_TEXT_TRANSLATION=["read"], GUILD_CHALLENGE_COMPLETED=["guild-completion"],
            GUILD_CHALLENGE_UPDATED=["guild-challenges", "guild-completion"],
            PLAYER_IMPULSE_APPLIED=["move"], RUNE_POWER_UPDATE=["halt"], RUNE_TYPE_UPDATE=["halt"],
            PLAYERBANKSLOTS_CHANGED=["bank-contents", "withdraw-bank"],
            MAIL_SHOW=["mail"], SEND_MAIL_MONEY_CHANGED=["clear-draft", "draft-money"],
            PORTRAITS_UPDATED=["halt"], FACTION_STANDING_CHANGED=["standing"], SPELL_UPDATE_USES=["spell-usability"],
            DISABLE_DECLINE_GUILD_INVITE=["move"], ENABLE_DECLINE_GUILD_INVITE=["halt"],
            TOOLTIP_DATA_UPDATE=["item-info"], UNIT_ARENA_COOLDOWNS_UPDATE=["spectate"],
            UPDATE_ACTIVE_BATTLEFIELD=["bg-entry", "bg-exit"],
            BINDINGS_LOADED=["load", "reload"], FIRST_FRAME_RENDERED=["render"],
            WORLD_STATE_TIMER_START=["timer-start"], WORLD_STATE_TIMER_STOP=["timer-stop"],
            COMPANION_LEARNED=["learn-companion"], COMPANION_UNLEARNED=["forget-companion"],
            PET_DISMISS_START=["dismiss-pet"], TRAINER_SERVICE_INFO_NAME_UPDATE=["trainer-name"],
            WEAPON_SLOT_CHANGED=["inventory", "repair-funds"], RECEIVED_ACHIEVEMENT_LIST=["achievements"],
            SPEC_INVOLUNTARILY_CHANGED=["talents"], PLAYER_LEARN_TALENT_FAILED=["talents"],
            TALENTS_INVOLUNTARILY_RESET=["talents"], GUILDTABARD_UPDATE=["guild-leader", "leave-guild"],
            TRADE_POTENTIAL_BIND_ENCHANT=["change-trade-offer"],
            TRADE_MONEY_CHANGED=["change-trade-offer"], TRADE_UPDATE=["change-trade-offer"],
            TRADE_TARGET_ITEM_CHANGED=["change-trade-offer"], UPDATE_INVENTORY_ALERTS=["repair", "repair-funds"],
            BAG_CONTAINER_UPDATE=["bag-resize", "inventory", "merchant", "socket-items"],
            MAIL_SUCCESS=["take-money"],
            MAIL_FAILED=["invalid-mail"],
            MAIL_CLOSED=["close-mail"],
            PLAYER_TRADE_MONEY=["trade-money"],
            GUILD_RANKS_UPDATE=["add-rank"],
            PET_STABLE_CLOSED=["close-stable"],
            BN_FRIEND_INVITE_LIST_INITIALIZED=["account-friends"],
            BN_FRIEND_ACCOUNT_ONLINE=["account-online"],
            BN_FRIEND_ACCOUNT_OFFLINE=["account-offline"],
            BN_FRIEND_INVITE_ADDED=["account-request"],
            BN_CUSTOM_MESSAGE_CHANGED=["status-message"],
            BN_FRIEND_INFO_CHANGED=["account-offline", "account-online", "favorite-friend"],
            NEW_WMO_CHUNK=["enter-building", "explore"], PLAYER_FARSIGHT_FOCUS_CHANGED=["enter-building", "explore"],
            CHANNEL_COUNT_UPDATE=["channel-roster"], CHANNEL_ROSTER_UPDATE=["channel-roster"],
            CHANNEL_FLAGS_UPDATED=["channel-roster"], CHANNEL_PASSWORD_REQUEST=["channel-roster"],
            CHANNEL_LEFT=["channel-invite"], CHANNEL_UI_UPDATE=["channel-invite", "channel-roster", "channels"],
            BN_FRIEND_INVITE_REMOVED=["decline-friend"],
            UPDATE_CHAT_COLOR=["chat-color"],
            UPDATE_ALL_UI_WIDGETS=["widget-set"],
            UPDATE_UI_WIDGET=["widget-row"],
            ARENA_CROWD_CONTROL_SPELL_UPDATE=["arena-cc"],
        )
        actions.update(
            PLAYER_ENTER_COMBAT=["start-attack"],
            PLAYER_LEAVE_COMBAT=["stop-attack"],
            PLAYER_STARTED_MOVING=["move"],
            PLAYER_STOPPED_MOVING=["halt"],
            UPDATE_OVERRIDE_ACTIONBAR=["halt", "move"],
            UPDATE_BONUS_ACTIONBAR=["halt", "move"],
            UPDATE_EXTRA_ACTIONBAR=["halt", "move"],
            UPDATE_VEHICLE_ACTIONBAR=["character", "vehicle-exit"],
            VEHICLE_UPDATE=["character", "vehicle-exit"],
            UNIT_POWER_BAR_SHOW=["move"],
            UNIT_POWER_BAR_HIDE=["halt"],
            UNIT_PHASE=["halt", "move"],
            INCOMING_RESURRECT_CHANGED=["halt", "move"],
            UNIT_MODEL_CHANGED=["halt", "move"],
            UNIT_PORTRAIT_UPDATE=["halt", "move"],
            UNIT_TARGETABLE_CHANGED=["unit-status"],
            MIRROR_TIMER_START=["submerge"],
            MIRROR_TIMER_PAUSE=["pause-breath"],
            MIRROR_TIMER_STOP=["surface"],
            SPELL_UPDATE_CHARGES=["charges", "form-cooldown"],
            ACTIONBAR_UPDATE_USABLE=["action-unusable"],
            LOOT_READY=["loot", "master-loot"], LOOT_OPENED=["loot", "master-loot"],
            UNIT_SPELLCAST_FAILED_QUIET=["failed_quiet"],
        )
        actions["CHAT_MSG_MONEY"] = inbound.pop("CHAT_MSG_MONEY") + ["money-notice"]
        actions.update(
            ACTION_RANGE_CHECK_UPDATE=["action-unusable"],
            ACTION_USABLE_CHANGED=["action-unusable"],
            PLAYER_LEVEL_CHANGED=["turn-in"],
            GROUP_FORMED=["group"],
            GROUP_LEFT=["leave-party"],
            INSPECT_READY=["inspect"],
            BOSS_KILL=["victory"],
            UNIT_EXITING_VEHICLE=["vehicle-exit"],
            WEAPON_ENCHANT_CHANGED=["halt", "move"],
            DISABLE_XP_GAIN=["move"],
            ENABLE_XP_GAIN=["halt"],
            BAG_NEW_ITEMS_UPDATED=["clear-new"],
            PET_STABLE_SHOW=["open-stable"],
            UPDATE_SHAPESHIFT_COOLDOWN=["form-cooldown"],
            UPDATE_SHAPESHIFT_USABLE=["form-locked"],
            PLAYER_FLAGS_CHANGED=["halt", "move"],
        )
        actions.update(
            LOADING_SCREEN_ENABLED=["travel"],
            LOADING_SCREEN_DISABLED=["zone"],
            PLAYER_DAMAGE_DONE_MODS=["stats"],
            PET_BAR_UPDATE_COOLDOWN=["form-cooldown"],
            PET_UI_UPDATE=["pet-training"],
            UNIT_PET_EXPERIENCE=["pet-training"],
            UNIT_HAPPINESS=["pet-training"],
        )
        actions.update(
            LFG_LIST_ACTIVE_ENTRY_UPDATE=["list-group", "unlist-group"],
            LFG_LIST_APPLICANT_UPDATED=["invite-applicant"],
            LFG_LIST_SEARCH_FAILED=["search-failed"], LFG_LIST_SEARCH_RESULTS_RECEIVED=["search-groups"],
            LFG_LIST_SEARCH_RESULT_UPDATED=["report-listing"],
            EDIT_MODE_LAYOUTS_UPDATED=["activate-layout", "save-layout"],
            PLAYER_IN_COMBAT_CHANGED=["combat"], ROLE_CHANGED_INFORM=["role"],
            UNIT_IN_RANGE_UPDATE=["disconnect", "reconnect"], UNIT_OTHER_PARTY_CHANGED=["disconnect", "reconnect"],
            UNIT_ENTERING_VEHICLE=["character"], UPDATE_STEALTH=["halt", "move"],
            UNIT_PET_TRAINING_POINTS=["pet-training"], ARENA_PREP_OPPONENT_SPECIALIZATIONS=["arena"],
            PVP_TIMER_UPDATE=["arena", "battleground"], PLAYER_PVP_KILLS_CHANGED=["arena"],
            QUEST_WATCH_UPDATE=["quest-progress"], QUEST_AUTOCOMPLETE=["quest-progress"],
            AREA_POIS_UPDATED=["death", "explore"], MAP_EXPLORATION_UPDATED=["death", "explore"],
            GAME_PAD_CONNECTED=["gamepad"], GAME_PAD_DISCONNECTED=["keyboard"],
            PET_ATTACK_START=["pet-attack"], PET_ATTACK_STOP=["pet-stop"], PET_BAR_UPDATE_USABLE=["pet-training"],
            SPELL_UPDATE_ICON=["spell-usability"], SPELL_TEXT_UPDATE=["spell-usability"],
            GAME_PAD_ACTIVE_CHANGED=["gamepad", "keyboard"],
            GAME_PAD_CONFIGS_CHANGED=["apply-gamepad"],
            SOCKET_INFO_UPDATE=["accept-gem", "open-socket", "preview-gem"],
            SOCKET_INFO_SUCCESS=["accept-gem"],
            SOCKET_INFO_CLOSE=["close-socket"],
            UNIT_SPELLCAST_RETICLE_TARGET=["reticle"],
            UNIT_SPELLCAST_RETICLE_CLEAR=["cancel-reticle"],
            CURRENT_SPELL_CAST_CHANGED=["cancel-reticle", "reticle"],
            ACTIONBAR_SHOWGRID=["drag-action"],
            ACTIONBAR_HIDEGRID=["drop-action"],
            PET_BAR_SHOWGRID=["drag-pet"],
            PET_BAR_HIDEGRID=["clear-pet"],
            UNIT_SPELLCAST_EMPOWER_START=["empower"],
            UNIT_SPELLCAST_EMPOWER_UPDATE=["empower-delay"],
            UNIT_SPELLCAST_EMPOWER_STOP=["empower"],
        )
        actions.update(CRITERIA_UPDATE=["criterion"], CRITERIA_EARNED=["criterion"],
                       TRACKED_ACHIEVEMENT_UPDATE=["criterion"], ACHIEVEMENT_EARNED=["earn-achievement"],
                       NEW_RECIPE_LEARNED=["learn-recipe"], TRADE_SKILL_NAME_UPDATE=["learn-recipe"])
        actions.update(PLAYER_AVG_ITEM_LEVEL_UPDATE=["inventory", "socket-items"], MASTERY_UPDATE=["stats"],
                       INSTANCE_GROUP_SIZE_CHANGED=["resize-instance"], SPELL_FLYOUT_UPDATE=["learn-flyout"])
        actions.update(VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED=["voice-speak", "voice-stop"],
                       VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED=["voice-speak"],
                       VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED=["voice-speak"],
                       VOICE_CHAT_CHANNEL_MEMBER_REMOVED=["voice-stop"],
                       VOICE_CHAT_COMMUNICATION_MODE_CHANGED=["voice-mode"],
                       VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED=["leave-voice", "transcribe"],
                       VOICE_CHAT_CHANNEL_DEACTIVATED=["leave-voice"], VOICE_CHAT_CHANNEL_REMOVED=["leave-voice", "voice-logout"])
        actions.update(PLAYER_SOFT_ENEMY_CHANGED=["units"], PLAYER_SOFT_FRIEND_CHANGED=["units"],
                       PLAYER_SOFT_INTERACT_CHANGED=["units"], PLAYER_MAX_LEVEL_UPDATE=["questgiver", "units"],
                       UNIT_DISTANCE_CHECK_UPDATE=["unit-status"], SEND_MAIL_COD_CHANGED=["clear-cod", "draft-cod"],
                       GOSSIP_CONFIRM=["confirm-gossip"], GOSSIP_CONFIRM_CANCEL=["cancel-gossip"])
        actions.update(CONFIRM_BINDER=["bind-setup"], RESURRECT_REQUEST=["death"], CONFIRM_XP_LOSS=["confirm-xp-loss"],
                       LOCALPLAYER_PET_RENAMED=["pet-rename"], LOOT_ROLLS_COMPLETE=["roll-batch-ended"],
                       LOOT_SLOT_CHANGED=["update-master-loot"], UPDATE_MASTER_LOOT_LIST=["update-master-loot"],
                       OPEN_MASTER_LOOT_LIST=["open-master-loot"], PLAYER_CAMPING=["camp"], PLAYER_LOOT_SPEC_UPDATED=["loot-spec"],
                       PLAY_MOVIE=["movie-start"], STOP_MOVIE=["movie-stop"], SOUNDKIT_FINISHED=["sound-finish"],
                       SETTINGS_LOADED=["settings-loaded"], TOYS_UPDATED=["toy-filter"])
        actions["QUEST_ACCEPT_CONFIRM"] = ["shared-quest"]
        actions.update(BAG_CLOSED=["bag-resize"], ITEM_PUSH=["confirm-loot"], DELETE_ITEM_CONFIRM=["delete-request"],
                       PARTY_KILL=["party-kill"], UNIT_COMBAT=["combat-hit", "party-kill"])
        actions.update(COMBO_TARGET_CHANGED=["questgiver", "units"], UNIT_MAX_HEALTH_MODIFIERS_CHANGED=["questgiver", "units"],
                       ENCOUNTER_STATE_CHANGED=["engage", "victory"], SCREENSHOT_FAILED=["screenshot-failure"],
                       UPDATE_CHAT_WINDOWS=["reset-chat"], UPDATE_FLOATING_CHAT_WINDOWS=["redock-chat"])
        actions["LFG_LOCK_INFO_RECEIVED"] = ["party-locks", "player-locks"]
        actions["CHANNEL_INVITE_REQUEST"] = ["channel-invite"]
        for suffix in ("MUTE_STATE_CHANGED", "VOLUME_CHANGED", "MEMBER_GUID_UPDATED", "MEMBER_MUTE_FOR_ALL_CHANGED",
                       "MEMBER_MUTE_FOR_ME_CHANGED", "MEMBER_SILENCED_CHANGED", "MEMBER_VOLUME_CHANGED"):
            actions["VOICE_CHAT_CHANNEL_" + suffix] = ["voice-controls"]
        actions.update(COMPANION_UPDATE=["dismount", "mount", "summon-companion"],
                       IMMERSIVE_INTERACTION_BEGIN=["immersive-start"], IMMERSIVE_INTERACTION_END=["immersive-end"],
                       SYSTEM_VISIBILITY_CHANGED=["navigation"])
        actions.update(inbound)
        for client in ("era", "forever"):
            expected = actions.copy()
            expected["IGNORELIST_UPDATE"] = ["ignore"]
            if client == "era":
                expected["TRACKED_ACHIEVEMENT_LIST_CHANGED"] = ["track-achievement"]
                expected.update(LOOT_HISTORY_FULL_UPDATE=["history", "resolve-roll"],
                                LOOT_HISTORY_ROLL_CHANGED=["resolve-roll"], LOOT_HISTORY_ROLL_COMPLETE=["resolve-roll"])
                expected.update(COMBAT_LOG_EVENT_UNFILTERED=["death"], COMBAT_LOG_EVENT=["death"])
                expected.update(PREVIEW_TALENT_PRIMARY_TREE_CHANGED=["preview-tree"], PREVIEW_TALENT_POINTS_CHANGED=["preview-player"],
                                PREVIEW_PET_TALENT_POINTS_CHANGED=["preview-pet"], PET_TALENT_UPDATE=["learn-pet"])
                expected["ARENA_TEAM_INVITE_REQUEST"] = ["incoming-arena"]
                expected.update(GLYPH_ADDED=["add-glyph"], GLYPH_UPDATED=["change-glyph"],
                                GLYPH_REMOVED=["remove-glyph"], USE_GLYPH=["use-glyph"])
                expected["NEW_AUCTION_UPDATE"] = ["auction-sell"]
                expected["CURSOR_CHANGED"] = ["auction-pickup", "auction-sell"] + expected["CURSOR_CHANGED"]
                expected["BAG_CONTAINER_UPDATE"] = sorted(["craft"] + expected["BAG_CONTAINER_UPDATE"])
                expected["PLAYERBANKBAGSLOTS_CHANGED"] = ["bank-slot"]
                expected.update(PLAYER_PVP_RANK_CHANGED=["questgiver", "units"],
                                UNIT_HEALTH_FREQUENT=["bind-setup", "death", "questgiver", "recover", "units"])
                expected.update(HEARTHSTONE_BOUND=["bind"], TRADE_SKILL_SHOW=["profession"], CRAFT_SHOW=["craft"],
                                CRAFT_CLOSE=["close-craft"], AUCTION_ITEM_LIST_UPDATE=["auction-search"])
            expected["BANK_BAG_SLOT_FLAGS_UPDATED"] = ["bank-filter"]
            expected["QUEST_POI_UPDATE"] = ["refresh-poi"]
            expected["UPDATE_EXPANSION_LEVEL"] = ["expansion-unlocked"]
            if client == "era":
                expected["COMPACT_UNIT_FRAME_PROFILES_LOADED"] = ["profiles-loaded"]
                expected["HONOR_XP_UPDATE"] = ["honor-change"]
            expected.update(NEUTRAL_FACTION_SELECT_RESULT=["choose-faction"],
                            PLAYER_CAN_GLIDE_CHANGED=["glide", "land"], PLAYER_IS_GLIDING_CHANGED=["glide", "land"])
            expected["SOCIAL_QUEUE_UPDATE"] = ["account-friends", "incoming-social-catalog", "incoming-social-reset"]
            expected.update(ADVENTURE_MAP_OPEN=["adventure-map"], ARCHAEOLOGY_SURVEY_CAST=["survey"],
                            ARCHAEOLOGY_CLOSED=["close-research"])
            expected.update(COLOR_OVERRIDE_UPDATED=["override"], COLOR_OVERRIDES_RESET=["reset-colors"])
            if client == "forever":
                expected["SHOW_FACTION_SELECT_UI"] = ["bind-setup"]
                expected["ACTIONBAR_SHOW_BOTTOMLEFT"] = ["request-bar"]
                expected["LET_RECENT_ALLIES_SEE_LOCATION_SETTING_UPDATED"] = ["location-privacy"]
                expected["WEAPON_SLOT_CHANGED"] = ["inventory", "repair-funds", "socket-items"]
                expected.update(DIEL_CYCLE_CHANGED=["day-night"], WEATHER_CHANGED=["rain"],
                                ANIMA_DIVERSION_OPEN=["anima-channel"], ANIMA_DIVERSION_CLOSE=["close-channel"],
                                COVENANT_RENOWN_CATCH_UP_STATE_UPDATE=["catch-up"],
                                RESEARCH_ARTIFACT_COMPLETE=["complete-artifact"],
                                SHOW_SUBSCRIPTION_INTERSTITIAL=["subscription"],
                                COVENANT_CHOSEN=["calling-board"], SOULBIND_ACTIVATED=["soulbind"],
                                CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN=["keystone-frame"],
                                CHALLENGE_MODE_KEYSTONE_SLOTTED=["slot-key"], CHALLENGE_MODE_START=["challenge-retry", "start-challenge"],
                                CHALLENGE_MODE_DEATH_COUNT_UPDATED=["challenge-death"], CHALLENGE_MODE_RESET=["reset-challenge"],
                                CHALLENGE_MODE_COMPLETED=["complete-challenge"], COVENANT_CALLINGS_UPDATED=["callings"],
                                TRACKED_ACHIEVEMENT_LIST_CHANGED=["tracked-list"],
                                LOOT_HISTORY_GO_TO_ENCOUNTER=["history-select"],
                                ACTIVE_DELVE_DATA_UPDATE=["delve-exit", "delve-tier"],
                                GARRISON_BUILDING_PLACED=["place-building"],
                                ARTIFACT_XP_UPDATE=["forge-power"], ARTIFACT_UPDATE=["forge-power"],
                                GARRISON_BUILDING_ACTIVATABLE=["board-tick"],
                                GARRISON_MISSION_FINISHED=["board-tick"], GARRISON_TALENT_UPDATE=["board-tick"],
                                GARRISON_RECRUITMENT_FOLLOWERS_GENERATED=["recruits"], GARRISON_RECRUIT_FOLLOWER_RESULT=["hire"],
                                GARRISON_TALENT_RESEARCH_STARTED=["research"],
                                GARRISON_FOLLOWER_ADDED=["hire"], GARRISON_TALENT_COMPLETE=["board-tick"],
                                GARRISON_SHOW_LANDING_PAGE=["mission-board"], GARRISON_HIDE_LANDING_PAGE=["leave-garrison"],
                                GARRISON_MISSION_NPC_OPENED=["mission-board"], GARRISON_MISSION_NPC_CLOSED=["leave-board"],
                                GARRISON_SHIPMENT_RECEIVED=["mission-offer"], GARRISON_RANDOM_MISSION_ADDED=["mission-offer"],
                                GARRISON_FOLLOWER_CATEGORIES_UPDATED=["follower-categories"],
                                GARRISON_FOLLOWER_REMOVED=["dismiss-follower"], GARRISON_MISSION_LIST_UPDATE=["board-tick", "send-mission"],
                                GARRISON_LANDINGPAGE_SHIPMENTS=["shipments"], SHIPMENT_UPDATE=["place-order"])
                expected.update(ADVENTURE_MAP_CLOSE=["adventure-close"],
                                PVP_ROLE_POPUP_SHOW=["arena"], PVP_ROLE_POPUP_HIDE=["battleground"],
                                LORE_TEXT_UPDATED_CAMPAIGN=["campaign-lore"])
                expected.update(NAVIGATION_FRAME_CREATED=["navigation-start"], NAVIGATION_DESTINATION_REACHED=["arrival"],
                                NAVIGATION_FRAME_DESTROYED=["vignette"])
                expected["BAG_CONTAINER_UPDATE"] = sorted(["auction-stock", "bank-tabs"] + expected["BAG_CONTAINER_UPDATE"])
                expected.update(PLAYER_PVP_RANK_CHANGED=["questgiver", "units"], ACTIVE_PLAYER_SPECIALIZATION_CHANGED=["specialization"],
                                WAYPOINT_UPDATE=["quest-progress"], PING_SYSTEM_ERROR=["ping-retry"],
                                PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED=["bank-tabs"],
                                PLAYERBANKSLOTS_CHANGED=["bank-contents", "bank-tabs", "withdraw-bank"])
                expected["TRADE_POTENTIAL_REMOVE_TRANSMOG"] = ["change-trade-offer"]
                expected.update(AVOIDANCE_UPDATE=["stats"], LIFESTEAL_UPDATE=["stats"],
                                TALKINGHEAD_REQUESTED=["dialogue"], TALKINGHEAD_CLOSE=["end-dialogue"],
                                PLAYER_CHOICE_UPDATE=["player-choice"], PLAYER_CHOICE_CLOSE=["close-choice"],
                                PLAYER_INTERACTION_MANAGER_FRAME_HIDE=["close-bank", "close-channel", "close-choice", "close-healer", "close-innkeeper", "close-registrar"],
                                HEARTHSTONE_BOUND=["bind"], RESEARCH_ARTIFACT_UPDATE=["complete-artifact", "research"],
                                PLAYER_PVP_TALENT_UPDATE=["learn-pvp"])
                expected["CONTENT_TRACKING_UPDATE"] = ["track-achievement"]
                expected.update(LOOT_HISTORY_UPDATE_ENCOUNTER=["history"], LOOT_HISTORY_UPDATE_DROP=["resolve-roll"],
                                LOOT_HISTORY_CLEAR_HISTORY=["clear-history"])
                expected.update(PLAYER_MAP_CHANGED=["zone"], WORLD_CURSOR_TOOLTIP_UPDATE=["world-hover", "world-leave"],
                                UPDATE_ACTIVE_BATTLEFIELD=["bg-entry", "bg-exit", "match-leave", "match-start"],
                                CONTENT_TRACKING_LIST_UPDATE=["tracked-list"],
                                TRAIT_CONFIG_CREATED=["new-config"], TRAIT_CONFIG_DELETED=["delete-config"],
                                TRAIT_TREE_CHANGED=["commit-failure-setup"],
                                TRACKED_RECIPE_UPDATE=["track-recipe"])
                expected.update(BANK_TABS_CHANGED=["buy-tab"], BANK_TAB_SETTINGS_UPDATED=["rename-tab"],
                                ACCOUNT_MONEY=["account-withdrawal"],
                                GUILDBANKBAGSLOTS_CHANGED=["bank", "query-bank"], GUILDBANKFRAME_OPENED=["bank"],
                                GUILDBANKFRAME_CLOSED=["close-bank"])
                expected.update(LFG_UPDATE=["queue-dungeon"], LFG_QUEUE_STATUS_UPDATE=["queue-dungeon"])
                expected.update(UNIT_POWER_POINT_CHARGE=["questgiver", "units"], PLAYER_PVP_FLAG_CHANGED=["death", "pvp"])
                expected.update(SUPER_TRACKING_CHANGED=["supertrack-quest"], PLAYER_SWING_RANGE_UPDATE=["attack-target", "comparison-target"],
                                PVP_MATCH_STATE_CHANGED=["match-end", "match-leave", "match-start"],
                                USER_WAYPOINT_UPDATED=["waypoint"], QUEST_DATA_LOAD_RESULT=["quest-data"],
                                TRADE_SKILL_SHOW=["open-recipe", "profession"], REPLICATE_ITEM_LIST_UPDATE=["auction-replicate"])
                expected.update(SHARD_TRANSFER_IMMINENT=["shard-warning"], SHARD_TRANSFER_CANCELLED=["shard-cancel"],
                                SHARD_TRANSFER=["shard-complete"])
                expected.update(MAJOR_FACTION_UNLOCKED=["renown-unlock"], MAJOR_FACTION_RENOWN_LEVEL_CHANGED=["renown-level"],
                                WORLD_LOOT_OBJECT_INFO_UPDATED=["world-loot-update"])
                expected.update(TRAIT_NODE_CHANGED=["stage-failed-commit"], CONFIG_COMMIT_FAILED=["commit-failure"])
                expected.update(TRAIT_CONFIG_UPDATED=["rename-config"], PLAYER_FLAGS_CHANGED=["halt", "move", "war-mode", "zone-pvp"])
                expected.update(PLAYER_SWING=["player-swing"], INPUT_DEVICE_INTERFACE_TRANSITION=["controller", "keyboard"],
                                TRAIT_CONFIG_LIST_UPDATED=["commit-failure-setup", "traits"],
                                TRAIT_TREE_CURRENCY_INFO_UPDATED=["stage-failed-commit"])
                expected.update(GAME_RULES_CHANGED=["hardcore-duel", "hardcore-end"],
                                ACTIVE_COMBAT_CONFIG_CHANGED=["commit-failure-setup", "specialization", "traits"],
                                HONOR_XP_UPDATE=["questgiver", "units"], HONOR_LEVEL_UPDATE=["questgiver", "units"],
                                PERKS_ACTIVITIES_UPDATED=["activities"], PERKS_ACTIVITIES_TRACKED_LIST_CHANGED=["track-activity"],
                                OPEN_SPLASH_SCREEN=["show-news"], VIGNETTES_UPDATED=["cemetery-map", "minimap", "vignette"],
                                VIGNETTE_MINIMAP_UPDATED=["minimap"], CRITERIA_COMPLETE=["criterion"],
                                ACHIEVEMENT_SEARCH_UPDATED=["achievement-search"],
                                CHAT_MSG_COLLECTED_APPEARANCE=["incoming-chat"])
            expected.update(COOLDOWN_VIEWER_TABLE_HOTFIXED=["cooldown-hotfix"],
                            PET_SPECIALIZATION_CHANGED=["pet-specialization"],
                            TRANSMOG_COLLECTION_SOURCE_ADDED=["collect-appearance"],
                            TRANSMOG_COLLECTION_SOURCE_REMOVED=["remove-appearance"],
                            COOLDOWN_VIEWER_DATA_LOADED=["cooldowns-loaded"],
                            COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED=["cooldown-override"])
            expected["LFG_UPDATE_RANDOM_INFO"] = ["finder", "leave-finder"]
            expected["NEW_PET_ADDED"] = ["pet-collection"]
            expected.update(SCENARIO_SPELL_UPDATE=["criterion"], SCENARIO_POI_UPDATE=["scenario"],
                            SCENARIO_UPDATE=["criterion", "next-stage", "scenario", "scenario-end"],
                            SCENARIO_CRITERIA_UPDATE=["criterion"], SCENARIO_COMPLETED=["scenario-end"])
            expected.update(LFG_ROLE_CHECK_SHOW=["role-check"], LFG_READY_CHECK_SHOW=["ready-check"],
                            LFG_PROPOSAL_SHOW=["offer", "retry-offer", "third-offer"],
                            LFG_PROPOSAL_UPDATE=["accept-offer", "accept-retry"],
                            LFG_PROPOSAL_DONE=["reject-offer"], LFG_PROPOSAL_FAILED=["group-failed"],
                            LFG_PROPOSAL_SUCCEEDED=["group-ready"])
            client_inbound = set(inbound)
            for name in ("BONUS_ROLL_STARTED", "BONUS_ROLL_RESULT"):
                expected[name] = ["incoming-loot"]
                client_inbound.add(name)
            if client == "era":
                expected.update(ECLIPSE_DIRECTION_CHANGE=["halt"], TALENT_GROUP_ROLE_CHANGED=["talent-role"],
                                ACTIVE_PLAYER_SPECIALIZATION_CHANGED=["specialization"],
                                TRAIT_CONFIG_CREATED=["new-config"], TRAIT_CONFIG_DELETED=["delete-config"],
                                TRAIT_CONFIG_LIST_UPDATED=["delete-config", "new-config"],
                                LFG_UPDATE=["leave-queue"], LFG_QUEUE_STATUS_UPDATE=["leave-queue", "queue-snapshot"],
                                TRAIT_TREE_CHANGED=["commit-failure-setup"],
                                TRAIT_NODE_ENTRY_UPDATED=["commit-failure-setup"],
                                TRAIT_NODE_CHANGED=["stage-failed-commit", "stage-retry"],
                                TRAIT_TREE_CURRENCY_INFO_UPDATED=["stage-failed-commit", "stage-retry"],
                                CONFIG_COMMIT_FAILED=["commit-failure"], TRAIT_CONFIG_UPDATED=["commit-retry"])
                client_inbound.add("ARENA_TEAM_INVITE_REQUEST")
                expected["ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED"] = ["incoming-account-currency"]
                expected["REPLICATE_ITEM_LIST_UPDATE"] = ["incoming-auction-replication"]
                client_inbound.update(("ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED", "REPLICATE_ITEM_LIST_UPDATE"))
            if client == "forever":
                expected["ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED"] = ["account-currency"]
                expected["CURRENCY_TRANSFER_LOG_UPDATE"] = ["account-currency"]
                client_inbound.add("CHAT_MSG_COLLECTED_APPEARANCE")
                for name in ("CHAT_MSG_PING", "CHAT_MSG_GUILD_ITEM_LOOTED"):
                    expected[name] = ["incoming-chat"]
                    client_inbound.add(name)
                expected["CHAT_MSG_CHANNEL_LEAVE_PREVENTED"] = ["leave-required-channel"]
                expected["ECLIPSE_DIRECTION_CHANGE"] = ["incoming-eclipse"]
                client_inbound.add("ECLIPSE_DIRECTION_CHANGE")
                expected["ITEM_CHANGED"] = ["incoming-item"]
                client_inbound.add("ITEM_CHANGED")
                for name in ("CANCEL_ALL_LOOT_ROLLS", "ENCOUNTER_LOOT_RECEIVED",
                             "CONFIRM_DISENCHANT_ROLL", "MAIN_SPEC_NEED_ROLL", "QUEST_LOOT_RECEIVED", "QUEST_CURRENCY_LOOT_RECEIVED"):
                    expected[name] = ["incoming-loot"]
                    client_inbound.add(name)
            # Each additional state transition must preserve the prior action paths.
            def also(event, *actions):
                expected[event] = sorted(expected[event] + list(actions))

            if client == "era":
                also("CURSOR_CHANGED", "pick-up-auction-stack", "select-auction-stack")
                also("AUCTION_HOUSE_SHOW", "incoming-multisell-deposit")
                also("INSPECT_READY", "inspect-honor-target")
                also("NEW_AUCTION_UPDATE", "post-auction-stacks", "select-auction-stack")
            also("QUEST_DETAIL", "select-quest-for-item-refresh")
            also("GOSSIP_CLOSED", "incoming-gossip-code-withdrawn")
            if client == "era":
                also("TRAIT_NODE_ENTRY_UPDATED", "incoming-seed-trait-config", "incoming-update-trait-config")
            also("AUCTION_HOUSE_SHOW", "incoming-auction-delivery-delay")
            also("AUCTION_HOUSE_CLOSED", "incoming-auction-delivery-close")
            if client == "era":
                also("AUCTION_HOUSE_CLOSED", "incoming-auction-disabled")
            also("MAIL_SHOW", "incoming-inbox-removal-setup")
            also("MAIL_SUCCESS", "inbox-delete", "inbox-return")
            also("MAIL_CLOSED", "incoming-inbox-removal-close")
            also("BAG_CONTAINER_UPDATE", "incoming-held-bag-open-request")
            also("INCOMING_SUMMON_CHANGED", "incoming-summon-offer", "incoming-summon-withdrawn")
            also("PLAYER_UNGHOST", "incoming-summon-offer")
            if client == "forever":
                also("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "close-covenant-preview", "close-island-queue",
                     "close-runeforge", "incoming-leave-runeforge")
                also("GARRISON_BUILDING_PLACED", "garrison-start-building", "garrison-start-second-building")
                also("GARRISON_BUILDING_ACTIVATABLE", "garrison-construction-finished")
                also("CONTENT_TRACKING_LIST_UPDATE", "incoming-tracking-disabled", "incoming-tracking-catalogs", "incoming-tracking-metadata")
                also("GARRISON_MISSION_LIST_UPDATE", "garrison-open-mission-chest")
            also("PLAYER_SOFT_INTERACT_CHANGED", "incoming-player-transition-reset", "incoming-trial-and-soft-target-setup")
            also("PLAYER_HOUSE_LIST_UPDATED", "housing-purchase-plot")
            also("HOUSE_PLOT_ENTERED", "housing-finder-reserve")
            also("HOUSE_EDITOR_MODE_CHANGED", "decor-basic-mode", "decor-customize-mode", "decor-expert-mode",
                 "housing-layout-editor-enter", "housing-layout-editor-leave", "housing-layout-mode")
            if client == "forever":
                also("HOUSE_EDITOR_MODE_CHANGED", "housing-blueprint-import-room")
            also("ADVENTURE_MAP_OPEN", "incoming-adventure-map-open")
            if client == "forever":
                also("ADVENTURE_MAP_CLOSE", "incoming-adventure-map-close")
            also("MERCHANT_SHOW", "incoming-item-merchant-open")
            also("MERCHANT_UPDATE", "item-merchant-remove-trade-timer-confirm")
            also("MERCHANT_CLOSED", "incoming-item-merchant-close")
            also("CURSOR_CHANGED", "item-merchant-remove-trade-timer", "item-merchant-remove-trade-timer-confirm")
            also("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "close-tabard-vendor")
            also("SOCIAL_QUEUE_UPDATE", "incoming-who-directory")
            also("LFG_LIST_ACTIVE_ENTRY_UPDATE", "list-premade")
            if client == "forever":
                also("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "close-contribution-collector")
                also("CURSOR_CHANGED", "add-item-to-scrapping-machine", "pick-up-scrappable-item")
                also("COMBAT_TEXT_UPDATE", "incoming-sturdiness", "incoming-sturdiness-reset")
                also("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "close-scrapping-machine")
                also("GOSSIP_CLOSED", "restore-gossip-after-refresh")
                also("LFG_ROLE_CHECK_SHOW", "incoming-dungeon-reward", "incoming-dungeon-role-check")
            also("CURSOR_CHANGED", "socket-bind-gem", "socket-bind-preview", "socket-refund-gem", "socket-refund-preview")
            also("SOCKET_INFO_UPDATE", "socket-bind-open", "socket-bind-preview", "socket-refund-open", "socket-refund-preview")
            also("SOCKET_INFO_CLOSE", "socket-close-bind", "socket-close-refund")
            also("INCOMING_SUMMON_CHANGED", "cancel-travel-summon", "enter-spirit-healer-range", "incoming-travel-summon")
            also("SOCIAL_QUEUE_UPDATE", "incoming-service-catalog", "incoming-service-catalog-reset")
            also("BN_CONNECTED", "incoming-service-catalog")
            also("BN_DISCONNECTED", "incoming-service-catalog-reset")
            also("GUILD_ROSTER_UPDATE", "incoming-required-guild-rename", "incoming-service-guild-reset",
                 "incoming-guild-rewards", "incoming-guild-rename-status")
            for event in ("UPDATE_VEHICLE_ACTIONBAR", "VEHICLE_UPDATE"):
                also(event, "incoming-vehicle-indicator", "leave-indicated-vehicle")
            for event in ("UNIT_EXITING_VEHICLE", "UNIT_EXITED_VEHICLE"):
                also(event, "leave-indicated-vehicle")
            also("PLAYER_UNGHOST", "spirit-heal-wave")
            also("LFG_READY_CHECK_SHOW", "incoming-battleground-ready", "incoming-battleground-ready-again")
            if client == "era":
                also("UNIT_HEALTH_FREQUENT", "enter-spirit-healer-range", "incoming-travel-reset", "spirit-heal-wave")
            else:
                also("GUILD_ROSTER_UPDATE", "incoming-discord-status", "incoming-guild-leadership",
                     "transfer-guild-leadership")
                also("ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED", "currency-transfer-balances")
                also("CURRENCY_TRANSFER_LOG_UPDATE", "currency-transfer-balances", "currency-transfer-complete")
                also("AUCTION_HOUSE_SHOW", "incoming-commodity-listings")
                also("TRANSMOG_COLLECTION_SOURCE_ADDED", "outfit-wardrobe")
            weights = usage.copy()
            weights.update({name: [1] for name in expected})
            report = cov.event_delivery(client, weights, inventory=True)
            catalog = report["catalog"]
            self.assertEqual(catalog["payloadMismatches"], [])
            self.assertEqual(catalog["payloadTypeMismatches"], [])
            self.assertEqual(catalog["payloadNilGUIDs"], report["payloadNilGUIDs"])
            # Both catalogs list the status event without a payload declaration.
            self.assertIn("UPDATE_GM_STATUS", catalog["payloadUnchecked"])
            # Check unused callbacks against the full manifest without adding usage weights.
            paths = {
                "advance-guild-stream-marker": "STREAM_VIEW_MARKER_UPDATED",
                "favorite-transmog-set": "TRANSMOG_SETS_UPDATE_FAVORITE",
                "request-quit": "PLAYER_QUITING",
                "request-guild-rename-status": "GUILD_RENAME_STATUS_UPDATE",
                "check-guild-rename": "GUILD_RENAME_NAME_CHECK",
                "request-guild-rename": "REQUESTED_GUILD_RENAME_RESULT",
                "request-guild-rename-refund": "GUILD_RENAME_REFUND_RESULT",
                "incoming-guild-rewards": "GUILD_REWARDS_LIST_UPDATE",
                "incoming-required-guild-rename": "GUILD_RENAME_REQUIRED",
                "incoming-broadcast-loaded": "BN_CUSTOM_MESSAGE_LOADED",
                "block-at-capacity": "BN_BLOCK_FAILED_TOO_MANY",
                "incoming-chat-disconnect": "CHAT_SERVER_DISCONNECTED",
                "incoming-chat-reconnect": "CHAT_SERVER_RECONNECTED",
                "incoming-community-roster-change": "CLUB_MEMBER_ADDED CLUB_MEMBER_PRESENCE_UPDATED AVATAR_LIST_UPDATED",
                "incoming-community-invitation": "CLUB_INVITATION_ADDED_FOR_SELF",
                "incoming-community-removal-and-finder-status": "CLUB_REMOVED_MESSAGE CLUB_FINDER_ENABLED_OR_DISABLED",
                "incoming-voice-channel-refresh": "VOICE_CHAT_CHANNEL_DISPLAY_NAME_CHANGED "
                                                  "VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED VOICE_CHAT_TTS_VOICES_UPDATE "
                                                  "VOICE_CHAT_CHANNEL_PTT_CHANGED VOICE_CHAT_PTT_BUTTON_PRESSED_STATE_CHANGED "
                                                  "VOICE_CHAT_SILENCED_CHANGED VOICE_CHAT_SPEAK_FOR_ME_ACTIVE_STATUS_UPDATED",
                "incoming-voice-devices": "VOICE_CHAT_INPUT_DEVICES_UPDATED VOICE_CHAT_OUTPUT_DEVICES_UPDATED",
                "incoming-item-bind-enchant": "BIND_ENCHANT",
                "incoming-item-replace-enchant": "REPLACE_ENCHANT",
                "incoming-item-end-bound-tradeable": "END_BOUND_TRADEABLE",
                "item-use-no-refund": "USE_NO_REFUND_CONFIRM",
                "item-use-bind": "USE_BIND_CONFIRM",
                "item-confirm-before-use": "CONFIRM_BEFORE_USE",
                "item-merchant-remove-trade-timer": "MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL",
                "incoming-duel-out-of-bounds": "DUEL_OUTOFBOUNDS",
                "incoming-duel-in-bounds": "DUEL_INBOUNDS",
                "incoming-target-died": "PLAYER_TARGET_DIED",
                "incoming-vehicle-pitch-change": "VEHICLE_ANGLE_UPDATE",
                "incoming-toy-learned": "NEW_TOY_ADDED",
                "incoming-dig-sites": "RESEARCH_ARTIFACT_DIG_SITE_UPDATED",
                "incoming-loot-toasts": "SHOW_LOOT_TOAST SHOW_LOOT_TOAST_UPGRADE SHOW_PVP_FACTION_LOOT_TOAST "
                                        "SHOW_RATED_PVP_REWARD_TOAST SHOW_LOOT_TOAST_LEGENDARY_LOOTED",
                "collect-appearance": "TRANSMOG_COLLECTION_UPDATED",
                "remove-appearance": "TRANSMOG_COLLECTION_UPDATED",
                "create-custom-set": "TRANSMOG_CUSTOM_SETS_CHANGED",
                "rename-custom-set": "TRANSMOG_CUSTOM_SETS_CHANGED",
                "modify-custom-set": "TRANSMOG_CUSTOM_SETS_CHANGED",
                "delete-custom-set": "TRANSMOG_CUSTOM_SETS_CHANGED",
                "incoming-camera-turn": "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED",
                "incoming-alternative-language": "LANGUAGE_LIST_CHANGED ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED",
                "incoming-initial-club-list": "INITIAL_CLUBS_LOADED",
                "use-party-class-colors": "UPDATE_CHAT_COLOR_NAME_BY_CLASS",
                "incoming-speech-start": "VOICE_CHAT_TTS_PLAYBACK_STARTED",
                "incoming-speech-failure": "VOICE_CHAT_TTS_PLAYBACK_FAILED",
                "incoming-auction-disabled": "AUCTION_HOUSE_DISABLED",
                "incoming-auction-delivery-delay": "AUCTION_HOUSE_ITEM_DELIVERY_DELAY_UPDATE",
                "incoming-held-bag-open-request": "BAG_OPEN",
                "inbox-delete": "CLOSE_INBOX_ITEM",
                "inbox-return": "CLOSE_INBOX_ITEM",
                "incoming-battlemaster-show-with-vehicles": "BATTLEFIELDS_SHOW PVP_VEHICLE_INFO_UPDATED",
                "incoming-battlemaster-closed": "BATTLEFIELDS_CLOSED",
                "incoming-war-game-invite-expired": "BATTLEFIELD_QUEUE_TIMEOUT",
                "incoming-cemetery-list-from-gossip": "REQUEST_CEMETERY_LIST_RESPONSE",
                "incoming-gossip-code-prompt": "GOSSIP_ENTER_CODE",
                "incoming-gossip-map-pin": "DYNAMIC_GOSSIP_POI_UPDATED",
                "incoming-quest-offer-item-change": "QUEST_ITEM_UPDATE",
                "incoming-bonus-enabled": "BONUS_ROLL_ACTIVATE",
                "incoming-bonus-disabled": "BONUS_ROLL_DEACTIVATE",
                "incoming-bonus-failure": "BONUS_ROLL_FAILED",
                "incoming-pending-talent-wipe": "CONFIRM_TALENT_WIPE",
                "incoming-pending-group-invite": "GROUP_INVITE_CONFIRMATION",
                "incoming-instance-boot-lock": "INSTANCE_BOOT_START INSTANCE_LOCK_START",
                "incoming-instance-lock-warning": "INSTANCE_BOOT_STOP INSTANCE_LOCK_WARNING",
                "incoming-instance-lock-cleared": "INSTANCE_LOCK_STOP",
                "incoming-blocked-macro": "MACRO_ACTION_BLOCKED",
                "incoming-forbidden-macro": "MACRO_ACTION_FORBIDDEN",
                "incoming-report-result": "REPORT_PLAYER_RESULT",
                "incoming-save-limit": "SAVED_VARIABLES_TOO_LARGE",
                "incoming-download": "STREAMING_ICON",
                "incoming-system-message": "SYSMSG",
                "token-listed-distributions": "TOKEN_DISTRIBUTIONS_UPDATED",
                "token-market-price": "TOKEN_MARKET_PRICE_UPDATED",
                "incoming-token-market-status": "TOKEN_STATUS_CHANGED",
                "incoming-update-trait-config": "TRAIT_COND_INFO_CHANGED TRAIT_NODE_CHANGED_PARTIAL TRAIT_SUB_TREE_CHANGED",
                "incoming-regional-chat-disabled-alert": "ALERT_REGIONAL_CHAT_DISABLED",
                "incoming-auction-commodity-won": "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION",
                "incoming-auction-error": "AUCTION_HOUSE_SHOW_ERROR",
                "incoming-auction-notification": "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION AUCTION_HOUSE_SHOW_NOTIFICATION",
                "incoming-auction-notification-without-id": "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",
                "incoming-bag-overflow": "BAG_OVERFLOW_WITH_FULL_INVENTORY",
                "incoming-summon-withdrawn": "CANCEL_SUMMON",
                "incoming-corpse-instance": "CORPSE_IN_INSTANCE",
                "equip-refundable": "EQUIP_BIND_REFUNDABLE_CONFIRM",
                "equip-tradeable": "EQUIP_BIND_TRADEABLE_CONFIRM",
                "incoming-chat-suppressed": "NOTIFY_CHAT_SUPPRESSED",
                "incoming-corpse-skinned": "PLAYER_SKINNED",
                "incoming-account-save-enabled": "ACCOUNT_SAVE_ENABLED_UPDATE",
                "incoming-account-save-complete": "ACCOUNT_SAVE_RESULT ACCOUNT_LOCKED_POST_SAVE_UPDATE",
                "incoming-account-save-reset": "ACCOUNT_SAVE_ENABLED_UPDATE ACCOUNT_LOCKED_POST_SAVE_UPDATE",
                "refresh-account-store": "ACCOUNT_STORE_FRONT_UPDATED",
                "purchase-store-item": "ACCOUNT_STORE_CURRENCY_AVAILABLE_UPDATED ACCOUNT_STORE_ITEM_INFO_UPDATED",
                "repeat-store-purchase": "ACCOUNT_STORE_TRANSACTION_ERROR",
                "refund-store-item": "ACCOUNT_STORE_CURRENCY_AVAILABLE_UPDATED ACCOUNT_STORE_ITEM_INFO_UPDATED",
                "validate-character-service-assignment": "ASSIGN_VAS_RESPONSE",
                "essence-activation-rejected": "AZERITE_ESSENCE_ACTIVATION_FAILED",
                "essence-close-forge": "AZERITE_ESSENCE_FORGE_CLOSE",
                "essence-pending": "PENDING_AZERITE_ESSENCE_CHANGED",
                "essence-clear-pending": "PENDING_AZERITE_ESSENCE_CHANGED",
                "catalog-shop-refund-disabled": "BULK_REFUND_RESULT_RECEIVED",
                "catalog-shop-open-disabled": "CATALOG_SHOP_DISABLED",
                "catalog-shop-refresh-unknown-balance": "CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE_FAILURE",
                "incoming-widget-display": "GENERIC_WIDGET_DISPLAY_SHOW",
                "request-current-affixes": "MYTHIC_PLUS_CURRENT_AFFIX_UPDATE",
                "photo-sharing-disabled-upload": "PHOTO_SHARING_PHOTO_UPLOAD_STATUS",
                "token-buy-disabled": "TOKEN_BUY_RESULT",
                "request-token-confirmation": "TOKEN_BUY_CONFIRM_REQUIRED",
                "incoming-club-error": "CLUB_ERROR",
                "incoming-mute-list": "MUTELIST_UPDATE",
                "incoming-social-reset": "MUTELIST_UPDATE",
                "incoming-voice-error": "VOICE_CHAT_ERROR",
                "incoming-token-auction-sold": "TOKEN_AUCTION_SOLD",
                "incoming-token-redeem-balance": "TOKEN_REDEEM_BALANCE_UPDATED",
                "incoming-token-redeem-confirmation": "TOKEN_REDEEM_CONFIRM_REQUIRED",
                "incoming-token-redeem-frame": "TOKEN_REDEEM_FRAME_SHOW",
                "incoming-token-redeem-game-time": "TOKEN_REDEEM_GAME_TIME_UPDATED",
                "incoming-token-redeem-result": "TOKEN_REDEEM_RESULT",
                "token-sell-confirmation": "TOKEN_SELL_CONFIRM_REQUIRED",
                "incoming-calendar-pending": "CALENDAR_ACTION_PENDING",
                "incoming-calendar-error": "CALENDAR_ACTION_PENDING CALENDAR_UPDATE_ERROR",
                "incoming-calendar-limit": "CALENDAR_UPDATE_ERROR_WITH_COUNT",
                "incoming-calendar-player-error": "CALENDAR_UPDATE_ERROR_WITH_PLAYER_NAME",
                "incoming-calendar-alarm": "CALENDAR_EVENT_ALARM",
                "incoming-auction-status": "AUCTION_HOUSE_AUCTIONS_EXPIRED AUCTION_HOUSE_NEW_BID_RECEIVED AUCTION_HOUSE_SCRIPT_DEPRECATED",
                "incoming-soft-target-interaction": "PLAYER_SOFT_TARGET_INTERACTION",
                "incoming-banked-trial-experience": "PLAYER_TRIAL_XP_UPDATE",
                "incoming-trial-money-cap": "TRIAL_CAP_REACHED_MONEY",
                "enable-taxi-benchmark": "ENABLE_TAXI_BENCHMARK",
                "disable-taxi-benchmark": "DISABLE_TAXI_BENCHMARK",
                "enable-low-level-raid": "ENABLE_LOW_LEVEL_RAID",
                "disable-low-level-raid": "DISABLE_LOW_LEVEL_RAID",
                "incoming-daily-instance": "DAILY_RESET_INSTANCE_WELCOME ENTERED_DIFFERENT_INSTANCE_FROM_PARTY",
                "incoming-raid-instance": "RAID_INSTANCE_WELCOME",
                "journal-difficulty": "EJ_DIFFICULTY_UPDATE",
                "incoming-journal-loot-data": "EJ_LOOT_DATA_RECIEVED",
                "incoming-azerite-before": "AZERITE_EMPOWERED_ITEM_EQUIPPED_STATUS_CHANGED",
                "incoming-azerite-changes": "AZERITE_EMPOWERED_ITEM_LOOTED AZERITE_ESSENCE_CHANGED "
                                            "AZERITE_ESSENCE_FORGE_OPEN AZERITE_ITEM_ENABLED_STATE_CHANGED",
                "incoming-dye-changes": "DYE_COLOR_CATEGORY_UPDATED DYE_COLOR_UPDATED",
                "incoming-black-market-open": "BLACK_MARKET_OPEN",
                "incoming-black-market-bid-notices": "BLACK_MARKET_OUTBID BLACK_MARKET_WON",
                "incoming-black-market-unavailable": "BLACK_MARKET_UNAVAILABLE",
                "incoming-club-stream-list": "CLUB_STREAMS_LOADED",
                "incoming-model-scene-data": "UI_MODEL_SCENE_INFO_UPDATED",
                "who-search": "WHO_LIST_UPDATE",
                "request-premade-activities": "LFG_LIST_AVAILABILITY_UPDATE",
                "select-premade-roles": "LFG_LIST_ROLE_UPDATE",
                "apply-to-premade": "LFG_LIST_APPLICATION_STATUS_UPDATED",
                "refresh-premade-applicants": "LFG_LIST_APPLICANT_LIST_UPDATED",
                "incoming-premade-expiry": "LFG_LIST_ENTRY_EXPIRED_TIMEOUT LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS",
                "restart-graphics": "GX_RESTARTED",
                "notched-display-mode": "NOTCHED_DISPLAY_MODE_CHANGED",
                "open-settings-panel": "SETTINGS_PANEL_OPEN",
                "incoming-player-report-submitted": "PLAYER_REPORT_SUBMITTED",
                "incoming-tabard-can-save": "TABARD_CANSAVE_CHANGED",
                "save-tabard": "TABARD_SAVE_PENDING",
                "filter-mount-collection": "MOUNT_JOURNAL_SEARCH_UPDATED",
                "upgrade-heirloom": "HEIRLOOMS_UPDATED HEIRLOOM_UPGRADE_TARGETING_CHANGED",
                "use-bind-on-action-item": "ACTION_WILL_BIND_ITEM",
                "console-font": "CONSOLE_FONT_SIZE_CHANGED",
                "console-message": "CONSOLE_MESSAGE",
                "console-log": "CONSOLE_LOG",
                "resolve-texture": "URL_TEXTURE_REQUEST_RESULT",
                "report-screenshot": "REPORT_SCREENSHOT_READY",
                "favorite-appearance": "TRANSMOG_COLLECTION_ITEM_FAVORITE_UPDATE",
                "refresh-appearances": "TRANSMOG_COLLECTION_ITEM_UPDATE",
                "socket-refund-confirmation": "SOCKET_INFO_REFUNDABLE_CONFIRM",
                "socket-bind-confirmation": "SOCKET_INFO_BIND_CONFIRM",
                "socket-locked-confirmation": "SOCKET_INFO_FAILURE",
                "black-market-request": "BLACK_MARKET_ITEM_UPDATE",
                "black-market-bid": "BLACK_MARKET_BID_RESULT",
                "black-market-close": "BLACK_MARKET_CLOSE",
                "follow-guide": "AUTOFOLLOW_BEGIN",
                "follow-scout": "AUTOFOLLOW_END AUTOFOLLOW_BEGIN",
                "incoming-vehicle-indicator": "PLAYER_GAINS_VEHICLE_DATA",
                "eject-passenger": "VEHICLE_PASSENGERS_CHANGED",
                "leave-indicated-vehicle": "PLAYER_LOSES_VEHICLE_DATA",
                "incoming-travel-summon": "CONFIRM_SUMMON",
                "enter-spirit-healer-range": "AREA_SPIRIT_HEALER_IN_RANGE",
                "spirit-heal-wave": "AREA_SPIRIT_HEALER_OUT_OF_RANGE",
                "trigger-tutorial": "TUTORIAL_TRIGGER",
                "incoming-battleground-ready-update": "LFG_READY_CHECK_UPDATE",
                "decline-battleground-ready": "LFG_READY_CHECK_DECLINED",
                "accept-battleground-ready": "LFG_READY_CHECK_PLAYER_IS_READY",
                "request-friends-of-friends": "BN_REQUEST_FOF_SUCCEEDED",
                "decline-community-invitation": "CLUB_INVITATION_REMOVED_FOR_SELF",
                "assign-community-role": "CLUB_MEMBER_ROLE_UPDATED CLUB_SELF_MEMBER_ROLE_UPDATED",
                "remove-community-member": "CLUB_MEMBER_REMOVED",
                "incoming-support-status": "QUICK_TICKET_SYSTEM_STATUS QUICK_TICKET_THROTTLE_CHANGED ITEM_RESTORATION_BUTTON_STATUS",
                "request-gm-player-info": "GM_PLAYER_INFO",
                "request-gm-status": "UPDATE_GM_STATUS",
                "request-survey": "SURVEY_DELIVERED",
                "submit-required-guild-rename": "REQUIRED_GUILD_RENAME_RESULT",
                "barber-zoom": "BARBER_SHOP_CAMERA_VALUES_UPDATED",
                "barber-apply": "BARBER_SHOP_APPEARANCE_APPLIED BARBER_SHOP_RESULT",
                "mail-attach": "MAIL_LOCK_SEND_ITEMS",
                "mail-confirm": "MAIL_UNLOCK_SEND_ITEMS MAIL_SEND_INFO_UPDATE",
                "mail-send": "MAIL_SEND_SUCCESS",
                "bind-equipment": "EQUIP_BIND_CONFIRM",
                "incoming-loot": "LOOT_ITEM_AVAILABLE LOOT_ITEM_ROLL_WON",
                "move": "PLAYER_STARTED_LOOKING PLAYER_STARTED_TURNING",
                "halt": "PLAYER_STOPPED_LOOKING PLAYER_STOPPED_TURNING",
                "incoming-spell-confirmation": "SPELL_CONFIRMATION_PROMPT",
                "incoming-self-resurrection": "SELF_RES_SPELL_CHANGED",
                "spell-confirmation-timeout": "SPELL_CONFIRMATION_TIMEOUT",
                "block-aura": "UNIT_AURA_BLOCKED",
                "clear-aura-blocks": "UNIT_AURA_BLOCK_LIST_CLEARED",
                "accept-pet-match": "PET_BATTLE_QUEUE_PROPOSAL_ACCEPTED",
                "decline-pet-match": "PET_BATTLE_QUEUE_PROPOSAL_DECLINED",
                "release-battle-pet": "PET_JOURNAL_PET_DELETED",
                "request-bnet-invite": "BNET_REQUEST_INVITE_CONFIRMATION",
                "request-chat-disable": "CHAT_DISABLED_CHANGE_FAILED",
                "create-community": "CLUB_ADDED",
                "request-community-ticket": "CLUB_TICKET_RECEIVED",
                "request-community-history": "CLUB_MESSAGE_HISTORY_RECEIVED",
                "send-community-message": "CLUB_MESSAGE_ADDED",
                "edit-community-message": "CLUB_MESSAGE_UPDATED",
                "leave-community": "CLUB_REMOVED",
                "test-microphone": "VOICE_CHAT_AUDIO_CAPTURE_STARTED",
                "stop-microphone-test": "VOICE_CHAT_AUDIO_CAPTURE_STOPPED",
                "stop-remote-voice": "VOICE_CHAT_TTS_PLAYBACK_FINISHED",
                "registrar": "GUILD_REGISTRAR_SHOW",
                "request-guild-member-recipes": "GUILD_TRADESKILL_UPDATE",
                "compare-achievements": "INSPECT_ACHIEVEMENT_READY",
                "incoming-quest-criterion": "QUEST_LOG_CRITERIA_UPDATE",
                "start-quest-session": "QUEST_SESSION_CREATED QUEST_SESSION_JOINED",
                "stop-quest-session": "QUEST_SESSION_DESTROYED QUEST_SESSION_LEFT",
                "incoming-pvp-offers": "WARGAME_REQUESTED WARGAME_INVITE_SENT WARGAME_REQUEST_RESPONSE",
                "pvp-options": "PVP_TYPES_ENABLED",
                "commentator-enter-match": "COMMENTATOR_ENTER_WORLD",
                "commentator-reset": "COMMENTATOR_RESET_SETTINGS",
            }
            if client == "era":
                paths.update({
                    "cancel-auction-stacks": "AUCTION_MULTISELL_FAILURE",
                    "close-quest-choice": "QUEST_CHOICE_CLOSE",
                    "incoming-quest-choice": "QUEST_CHOICE_UPDATE",
                    "post-auction-stacks": "AUCTION_MULTISELL_START AUCTION_MULTISELL_UPDATE",
                    "request-inspect-honor": "INSPECT_HONOR_UPDATE",
                    "select-product-choice": "PRODUCT_CHOICE_UPDATE",
                })
                paths["incoming-loot"] += " LOOT_HISTORY_AUTO_SHOW"
                paths["incoming-pvp-offers"] += " ARENA_TEAM_ROSTER_UPDATE"
            else:
                paths["incoming-alternative-language"] += " CAN_PLAYER_SPEAK_LANGUAGE_CHANGED"
                self.assertIn("incoming-leave-runeforge", catalog["triggers"]["RUNEFORGE_LEGENDARY_CRAFTING_CLOSED"])
                queries = ["auction-browse", "auction-item-page", "auction-more", "auction-search", "commodity-more", "commodity-search"]
                self.assertEqual(catalog["triggers"].get("AUCTION_HOUSE_NEW_RESULTS_RECEIVED"), queries)
                for stage in ("QUEUED", "SENT", "RESPONSE_RECEIVED"):
                    self.assertEqual(catalog["triggers"].get("AUCTION_HOUSE_THROTTLED_MESSAGE_" + stage),
                                     sorted(queries + ["auction-failed-browse"]))
                paths["incoming-age-restriction-alert"] = "ALERT_AGE_VERIFICATION_RESTRICTED"
                paths["incoming-regional-chat-send-failed"] = "CHAT_REGIONAL_SEND_FAILED"
                paths["incoming-bind-conversion"] = "CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM"
                paths["quest-sync-convert-raid"] = "CONVERT_TO_RAID_CONFIRMATION"
                paths["incoming-update-trait-config"] += " TRAIT_NODE_ENTRY_UPDATED"
                paths["collect-appearance"] += " TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED"
                paths.update({
                    "confirm-censored-premade-listing": "LFG_LIST_CENSORED_ACTIVE_ENTRY_UPDATE",
                    "expire-instance-abandon-vote": "INSTANCE_ABANDON_VOTE_FINISHED",
                    "incoming-speed-stat-update": "SPEED_UPDATE",
                    "join-legacy-raid-search": "UPDATE_LFG_LIST",
                    "leave-legacy-raid-search": "UPDATE_LFG_LIST",
                    "request-recent-allies": "RECENT_ALLIES_DATA_READY",
                    "request-scheduled-events": "EVENT_SCHEDULER_UPDATE",
                    "request-whisper-eligibility": "CAN_LOCAL_WHISPER_TARGET_RESPONSE",
                    "respond-instance-abandon-vote": "INSTANCE_ABANDON_VOTE_UPDATED",
                    "reveal-censored-premade-listing": "LFG_LIST_REVEALED_CENSORED_ACTIVE_ENTRY",
                    "set-recent-ally-note": "RECENT_ALLY_DATA_UPDATED",
                    "start-instance-abandon-vote": "INSTANCE_ABANDON_VOTE_STARTED",
                    "submit-contribution": "CONTRIBUTION_COLLECTOR_PENDING",
                    "incoming-item-replace-tradeskill-enchant": "REPLACE_TRADESKILL_ENCHANT",
                    "incoming-regional-offline": "CHAT_REGIONAL_STATUS_CHANGED",
                    "incoming-dungeon-party": "LFG_BOOT_PROPOSAL_UPDATE LFG_COOLDOWNS_UPDATED LFG_OFFER_CONTINUE",
                    "incoming-dungeon-reward": "LFG_COMPLETION_REWARD",
                    "incoming-dungeon-role-check": "LFG_ROLE_CHECK_UPDATE",
                    "select-dungeon-roles": "LFG_ROLE_UPDATE",
                    "confirm-dungeon-roles": "LFG_ROLE_CHECK_ROLE_CHOSEN",
                    "decline-dungeon-roles": "LFG_ROLE_CHECK_DECLINED",
                    "incoming-sturdiness": "STURDINESS_UPDATE",
                    "gamepad-free-look-hover": "GAME_PAD_ALLOW_HOVER_EVENTS_WITH_FREE_LOOK_CHANGED",
                    "refresh-gossip-options": "GOSSIP_OPTIONS_REFRESHED",
                    "incoming-external-event-url": "EXTERNAL_EVENT_URL_CHANGED",
                    "launch-fixture-external-event-url": "EXTERNAL_EVENT_LAUNCH_URL_RESULT",
                    "incoming-preferred-play-settings": "PREFERRED_PLAY_SETTINGS_UPDATED",
                    "incoming-client-scene": "CLIENT_SCENE_OPENED",
                    "incoming-client-scene-end": "CLIENT_SCENE_CLOSED",
                    "apply-mount-equipment": "MOUNT_EQUIPMENT_APPLY_RESULT",
                    "add-item-to-scrapping-machine": "SCRAPPING_MACHINE_ITEM_ADDED SCRAPPING_MACHINE_PENDING_ITEM_CHANGED",
                    "remove-item-from-scrapping-machine": "SCRAPPING_MACHINE_ITEM_REMOVED",
                    "incoming-item-interaction-charge": "ITEM_INTERACTION_CHARGE_INFO_UPDATED",
                    "select-item-for-conversion": "ITEM_INTERACTION_ITEM_SELECTION_UPDATED",
                    "guild-tab-name": "GUILDBANK_UPDATE_TABS",
                    "guild-tab-read": "GUILDBANK_UPDATE_TEXT",
                    "guild-tab-note": "GUILDBANK_TEXT_CHANGED",
                    "guild-tab-log": "GUILDBANKLOG_UPDATE",
                    "guild-withdraw": "GUILDBANK_UPDATE_MONEY GUILDBANK_UPDATE_WITHDRAWMONEY",
                    "compare-item": "TOOLTIP_SHOW_ITEM_COMPARISON",
                    "new-outfit": "TRANSMOG_OUTFITS_CHANGED",
                    "view-outfit": "VIEWED_TRANSMOG_OUTFIT_CHANGED",
                    "display-outfit": "TRANSMOG_DISPLAYED_OUTFIT_CHANGED",
                    "outfit-situation": "VIEWED_TRANSMOG_OUTFIT_SITUATIONS_CHANGED",
                    "outfit-secondary": "VIEWED_TRANSMOG_OUTFIT_SECONDARY_SLOTS_CHANGED",
                    "outfit-option": "VIEWED_TRANSMOG_OUTFIT_SLOT_OPTION_CHANGED",
                    "outfit-preview": "VIEWED_TRANSMOG_OUTFIT_SLOT_REFRESH",
                    "outfit-apply": "VIEWED_TRANSMOG_OUTFIT_SLOT_SAVE_SUCCESS",
                    "commodity-search": "COMMODITY_SEARCH_RESULTS_UPDATED",
                    "commodity-more": "COMMODITY_SEARCH_RESULTS_ADDED",
                    "commodity-unavailable-quote": "COMMODITY_PRICE_UNAVAILABLE",
                    "commodity-quote": "COMMODITY_PRICE_UPDATED",
                    "commodity-buy": "COMMODITY_PURCHASE_SUCCEEDED COMMODITY_PURCHASED",
                    "commodity-stale-confirmation": "COMMODITY_PURCHASE_FAILED",
                    "orders-open-customer": "CRAFTINGORDERS_SHOW_CUSTOMER",
                    "orders-customer-options": "CRAFTINGORDERS_CUSTOMER_OPTIONS_PARSED",
                    "orders-customer-favorite": "CRAFTINGORDERS_CUSTOMER_FAVORITES_CHANGED",
                    "orders-place": "CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE",
                    "orders-cancel": "CRAFTINGORDERS_ORDER_CANCEL_RESPONSE",
                    "orders-close-customer": "CRAFTINGORDERS_HIDE_CUSTOMER",
                    "orders-open-crafter": "CRAFTINGORDERS_SHOW_CRAFTER",
                    "orders-claim": "CRAFTINGORDERS_CLAIMED_ORDER_ADDED CRAFTINGORDERS_CLAIM_ORDER_RESPONSE",
                    "orders-release": "CRAFTINGORDERS_CLAIMED_ORDER_REMOVED CRAFTINGORDERS_RELEASE_ORDER_RESPONSE",
                    "orders-craft": "CRAFTINGORDERS_CLAIMED_ORDER_UPDATED CRAFTINGORDERS_CRAFT_ORDER_RESPONSE",
                    "orders-fulfill": "CRAFTINGORDERS_FULFILL_ORDER_RESPONSE",
                    "orders-reject": "CRAFTINGORDERS_REJECT_ORDER_RESPONSE",
                    "orders-close-crafter": "CRAFTINGORDERS_HIDE_CRAFTER",
                    "currency-transfer-rejected": "CURRENCY_TRANSFER_FAILED",
                    "currency-transfer-complete": "CURRENCY_TRANSFER_INITIATED CURRENCY_TRANSFER_SUCCESS",
                    "upgrade-select": "ITEM_UPGRADE_MASTER_SET_ITEM",
                    "upgrade-too-expensive": "ITEM_UPGRADE_FAILED",
                    "upgrade-affordable": "ITEM_UPGRADE_MASTER_UPDATE",
                    "attach-glyph": "ACTIVATE_GLYPH",
                    "hide-group-buff": "HIDDEN_GROUP_BUFFS_CHANGED",
                    "set-group-buff-alert": "GROUP_BUFF_VISUAL_ALERTS_CHANGED",
                    "incoming-archaeology-find": "ARCHAEOLOGY_FIND_COMPLETE",
                    "incoming-treasure-picker-flush": "TREASURE_PICKER_CACHE_FLUSH",
                    "incoming-service-catalog": "SOCIAL_UI_SYSTEM_STATUS_UPDATED",
                    "verify-recent-ally-invite": "CONFIRM_BATTLE_NET_FRIEND_INVITE_SHOW",
                    "incoming-discord-status": "DISCORD_STATUS_UPDATE",
                    "refresh-discord-servers": "DISCORD_SERVER_LIST_UPDATE",
                    "link-guild-discord": "DISCORD_LINK_UPDATE",
                    "separate-guild-discord-stream": "DISCORD_GUILD_SETTINGS_UPDATE",
                    "transfer-guild-leadership": "GUILD_RANKS_UPDATE_ACTIVE_PLAYER",
                    "close-mail": "MAIL_OPEN_ALL_CANCELED",
                    "change-trade-offer": "PLAYER_TRADE_CURRENCY TRADE_CURRENCY_CHANGED",
                    "auction-more": "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
                    "auction-bidder": "OWNED_AUCTION_BIDDER_INFO_RECEIVED",
                    "auction-bid": "BID_ADDED",
                    "auction-buy": "ITEM_PURCHASED AUCTION_HOUSE_PURCHASE_COMPLETED",
                    "auction-cancel": "AUCTION_CANCELED",
                    "auction-overstock": "AUCTION_HOUSE_POST_ERROR",
                    "auction-post": "AUCTION_HOUSE_POST_WARNING",
                    "auction-confirm": "AUCTION_HOUSE_AUCTION_CREATED",
                    "incoming-open-covenant-preview": "COVENANT_PREVIEW_OPEN",
                    "close-covenant-preview": "COVENANT_PREVIEW_CLOSE",
                    "garrison-close-architect": "GARRISON_ARCHITECT_CLOSED",
                    "garrison-activate-building": "GARRISON_BUILDING_ACTIVATED",
                    "garrison-cancel-construction": "GARRISON_BUILDING_REMOVED",
                    "garrison-building-specialization": "GARRISON_BUILDING_UPDATE",
                    "garrison-heal-follower": "GARRISON_FOLLOWER_HEALED",
                    "garrison-upgrade-follower": "GARRISON_FOLLOWER_UPGRADED",
                    "garrison-open-mission-chest": "GARRISON_MISSION_BONUS_ROLL_COMPLETE",
                    "garrison-complete-mission": "GARRISON_MISSION_COMPLETE_RESPONSE",
                    "garrison-close-recruiter": "GARRISON_RECRUITMENT_NPC_CLOSED",
                    "garrison-close-talent": "GARRISON_TALENT_NPC_CLOSED",
                    "garrison-close-tradeskill": "GARRISON_TRADESKILL_NPC_CLOSED",
                    "garrison-upgrade-eligibility": "GARRISON_UPGRADEABLE_RESULT",
                    "incoming-open-island-queue": "ISLANDS_QUEUE_OPEN",
                    "close-island-queue": "ISLANDS_QUEUE_CLOSE",
                    "close-runeforge": "RUNEFORGE_LEGENDARY_CRAFTING_CLOSED",
                    "incoming-open-runeforge": "RUNEFORGE_LEGENDARY_CRAFTING_OPENED",
                    "incoming-open-runeforge-upgrade": "RUNEFORGE_LEGENDARY_CRAFTING_OPENED",
                    "request-map-leaders": "CHALLENGE_MODE_LEADERS_UPDATE",
                    "request-map-list": "CHALLENGE_MODE_MAPS_UPDATE",
                    "request-chest-rewards": "CHEST_REWARDS_UPDATED_FROM_SERVER",
                    "incoming-tracking-disabled": "CONTENT_TRACKING_IS_ENABLED_UPDATE",
                    "incoming-instance-leaver": "INSTANCE_LEAVER_STATUS_CHANGED",
                    "incoming-instance-leaver-cleared": "INSTANCE_LEAVER_STATUS_CHANGED",
                    "incoming-tutorial-departure": "LEAVING_TUTORIAL_AREA",
                    "incoming-mentor": "MENTORSHIP_STATUS_CHANGED",
                    "perks-refund-closed-vendor": "PERKS_PROGRAM_RESULT_ERROR",
                    "shipment-crafter": "SHIPMENT_CRAFTER_INFO",
                    "soulbind-commit": "SOULBIND_CONDUIT_INSTALLED SOULBIND_CONDUIT_UNINSTALLED SOULBIND_NODE_UPDATED SOULBIND_PENDING_CONDUIT_CHANGED",
                    "soulbind-queue-removal": "SOULBIND_PENDING_CONDUIT_CHANGED",
                    "soulbind-queue-install": "SOULBIND_PENDING_CONDUIT_CHANGED",
                    "soulbind-select-branch": "SOULBIND_NODE_LEARNED SOULBIND_NODE_UNLEARNED SOULBIND_PATH_CHANGED",
                    "soulbind-close-forge": "SOULBIND_FORGE_INTERACTION_ENDED",
                    "favorite-owned-scene": "WARBAND_SCENE_FAVORITES_UPDATED",
                    "generate-weekly-rewards": "WEEKLY_REWARDS_UPDATE",
                    "claim-weekly-reward": "WEEKLY_REWARDS_UPDATE",
                    "incoming-voice-devices": "VOICE_CHAT_VOICE_PROVIDER_CHANGED",
                    "incoming-power-learned": "NEW_RUNEFORGE_POWER_ADDED RUNEFORGE_POWER_INFO_UPDATED",
                    "incoming-scene-unlock": "NEW_WARBAND_SCENE_ADDED",
                    "incoming-tracking-metadata": "TRACKABLE_INFO_UPDATE TRACKING_TARGET_INFO_UPDATE",
                    "incoming-pet-battle-stats": (
                        "PET_BATTLE_AURA_APPLIED PET_BATTLE_AURA_CANCELED PET_BATTLE_AURA_CHANGED "
                        "PET_BATTLE_HEALTH_CHANGED PET_BATTLE_LEVEL_CHANGED PET_BATTLE_MAX_HEALTH_CHANGED "
                        "PET_BATTLE_PET_TYPE_CHANGED PET_BATTLE_XP_CHANGED"),
                    "auction-dropped-query": "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
                    "auction-failed-browse": "AUCTION_HOUSE_BROWSE_FAILURE",
                    "auction-item-page": "ITEM_SEARCH_RESULTS_ADDED",
                    "commodity-search": "COMMODITY_SEARCH_RESULTS_RECEIVED",
                    "incoming-soft-target-area": "UNIT_AREA_CHANGED",
                    "incoming-guild-discord-chat": "CHAT_MSG_GUILD_DISCORD",
                    "incoming-pet-battle-chat": "CHAT_MSG_PET_BATTLE_COMBAT_LOG CHAT_MSG_PET_BATTLE_INFO",
                    "incoming-garrison-interactions": (
                        "GARRISON_ARCHITECT_OPENED GARRISON_INVASION_AVAILABLE GARRISON_RECRUITMENT_NPC_OPENED "
                        "GARRISON_SHIPYARD_NPC_OPENED GARRISON_TALENT_NPC_OPENED"),
                    "incoming-garrison-interactions-closed": "GARRISON_INVASION_UNAVAILABLE GARRISON_SHIPYARD_NPC_CLOSED",
                    "incoming-garrison-progression-and-rewards": (
                        "GARRISON_FOLLOWER_DURABILITY_CHANGED GARRISON_FOLLOWER_XP_CHANGED GARRISON_MISSION_REWARD_INFO"),
                    "incoming-adventure-quest-details": "ADVENTURE_MAP_QUEST_UPDATE",
                    "incoming-adventure-insets": "ADVENTURE_MAP_UPDATE_INSETS",
                    "incoming-adventure-offers": "ADVENTURE_MAP_UPDATE_POIS",
                    "incoming-archaeology-final-find": "ARTIFACT_DIGSITE_COMPLETE",
                    "incoming-auction-item-key-info": "ITEM_KEY_ITEM_INFO_RECEIVED",
                    "journal-quest": "AJ_QUEST_LOG_OPEN",
                    "map-quest-lines": "QUESTLINE_UPDATE",
                    "incoming-tutorial-combat": "TUTORIAL_COMBAT_EVENT",
                    "favorite-stable-pet": "PET_STABLE_FAVORITES_UPDATED",
                })
            speech = "VOICE_CHAT_SPEAK_FOR_ME_FEATURE_STATUS_UPDATED"
            self.assertIn("incoming-speech-disabled", catalog["triggers"][speech])
            self.assertEqual(speech in catalog["inboundOnly"], client == "era")
            if client == "era":
                paths["incoming-adventure-map-close"] = "ADVENTURE_MAP_CLOSE"
                paths["incoming-corpse-instance"] += " CORPSE_POSITION_UPDATE"
                paths["incoming-corpse-moved"] = "CORPSE_POSITION_UPDATE"
                paths["incoming-corpse-skinned"] += " CORPSE_POSITION_UPDATE"
            self.assertHousingCallbacks(client, catalog)
            for action, names in paths.items():
                for event in names.split():
                    self.assertIn(action, catalog["triggers"].get(event, []), (client, event))
                    self.assertEqual(event in catalog["inboundOnly"], action.startswith("incoming-"), event)
            self.assertEqual(report["payloadMismatches"], [])
            self.assertEqual(report["payloadTypeMismatches"], [])
            self.assertEqual([(r["event"], r["index"]) for r in report["payloadNilGUIDs"]], [
                ("CANCEL_PLAYER_COUNTDOWN", 1), ("PLAYER_SOFT_INTERACT_CHANGED", 1),
                ("UNIT_SPELLCAST_CHANNEL_STOP", 4), ("UNIT_SPELLCAST_EMPOWER_STOP", 5)])
            self.assertNotIn("CONFIRM_LOOT_ROLL", report["payloadTypeUnchecked"])
            self.assertNotIn("UNIT_SPELLCAST_SUCCEEDED", report["payloadTypeUnchecked"])
            self.assertEqual(report["payloadUnchecked"], [])
            self.assertEqual(report["inboundOnly"], sorted(client_inbound))
            self.assertEqual(report["names"], 11 + len(expected))
            absent = {"UNOBSERVED_EVENT"}
            self.assertEqual(report["observed"], report["names"] - len(absent))
            total = sum(row[0] for row in weights.values())
            self.assertEqual(report["weightedShare"], round((total - len(absent)) / total, 4))
            self.assertEqual(report["withoutInboundShare"], round((total - len(absent) - len(client_inbound)) / total, 4))
            for event, triggers in expected.items():
                self.assertEqual(report["triggers"].get(event), None if event in absent else triggers, event)
            for event in ("PLAYER_XP_UPDATE", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP"):
                self.assertEqual(report["triggers"][event], ["turn-in"])
            self.assertEqual(report["triggers"]["QUEST_WATCH_LIST_CHANGED"], ["watch"])
            self.assertEqual(report["triggers"]["PLAYER_LOGIN"], ["load", "reload"])
            self.assertIn("transfer", report["triggers"]["BAG_UPDATE"])
            self.assertEqual(report["triggers"]["PLAYER_REGEN_ENABLED"], ["combat"])
            for outcome in ("succeeded", "interrupted", "failed"):
                self.assertEqual(report["triggers"]["UNIT_SPELLCAST_" + outcome.upper()],
                                 ["instant-cast", outcome] if outcome == "succeeded" else [outcome])
            self.assertNotIn("NO_SUCH_EVENT", report["triggers"])
            self.assertEqual(report["unobserved"], sorted(absent))
            self.assertEqual(report["interface"], 11509 if client == "era" else 16001)

    @mock.patch.dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_packaged_high_use_names_have_substantive_answers(self):
        with open(cov.USAGE, encoding="utf-8") as f:
            usage = json.load(f)["usage"]
        for client in ("era", "forever"):
            names = [(cat, name) for cat in cov.HEADLINE
                     for name, row in usage[client].get(cat, {}).items() if row[0] >= 3]
            self.assertTrue(names)
            classes = cov.probe(client, names)
            if client == "forever":
                self.assertEqual(classes["frames", "PlayerChoiceFrame"], ("modeled", "after Blizzard_PlayerChoice loads"))
            target = cov.target(usage[client], classes, 3)
            self.assertFalse(target["gaps"], (client, target["gaps"][:5]))


    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def assertHousingCallbacks(self, client, catalog):
        # These operations run against explicit offline records on both clients.
        checks = {
            "incoming-housing-services-fixture": "HOUSING_SERVICES_AVAILABILITY_UPDATED",
            "incoming-housing-catalog-update": (
                "HOUSE_EDITOR_AVAILABILITY_CHANGED HOUSING_MARKET_AVAILABILITY_UPDATED "
                "HOUSING_CATALOG_CATEGORY_UPDATED HOUSING_CATALOG_SUBCATEGORY_UPDATED"),
            "housing-request-others": "VIEW_HOUSES_LIST_RECIEVED",
            "housing-request-characters": "PLAYER_CHARACTER_LIST_UPDATED",
            "housing-request-level-rewards": "RECEIVED_HOUSE_LEVEL_REWARDS",
            "housing-finder-request-list": "NEIGHBORHOOD_LIST_UPDATED",
            "housing-finder-request-data": "HOUSE_FINDER_NEIGHBORHOOD_DATA_RECIEVED",
            "housing-finder-search-friend": "B_NET_NEIGHBORHOOD_LIST_UPDATED",
            "housing-finder-decline": "DECLINE_NEIGHBORHOOD_INVITATION_RESPONSE",
            "housing-finder-reserve": "HOUSE_RESERVATION_RESPONSE_RECIEVED HOUSE_INFO_UPDATED",
            "housing-purchase-plot": "PURCHASE_PLOT_RESULT NEIGHBORHOOD_MAP_DATA_UPDATED",
            "housing-cornerstone-close": "CLOSE_PLOT_CORNERSTONE",
            "housing-current-info": "CURRENT_HOUSE_INFO_RECIEVED",
            "housing-save-settings": "CURRENT_HOUSE_INFO_UPDATED",
            "housing-neighborhood-request-info": "NEIGHBORHOOD_INFO_UPDATED",
            "housing-neighborhood-invite": "NEIGHBORHOOD_INVITE_RESPONSE",
            "housing-neighborhood-request-invites": "PENDING_NEIGHBORHOOD_INVITES_RECIEVED",
            "housing-neighborhood-cancel-invite": "CANCEL_NEIGHBORHOOD_INVITE_RESPONSE",
            "housing-neighborhood-promote": "UPDATE_BULLETIN_BOARD_MEMBER_TYPE",
            "housing-neighborhood-request-roster": "UPDATE_BULLETIN_BOARD_ROSTER",
            "housing-neighborhood-rename": "NEIGHBORHOOD_NAME_UPDATED",
            "housing-initiative-request-info": "NEIGHBORHOOD_INITIATIVE_UPDATED",
            "housing-initiative-request-log": "INITIATIVE_ACTIVITY_LOG_UPDATED",
            "housing-initiative-track": "INITIATIVE_TASKS_TRACKED_LIST_CHANGED INITIATIVE_TASKS_TRACKED_UPDATED",
            "housing-neighborhood-validate-name": "NEIGHBORHOOD_NAME_VALIDATED",
            "housing-neighborhood-validate-size": "NEIGHBORHOOD_GUILD_SIZE_VALIDATED",
            "housing-charter-create": "OPEN_NEIGHBORHOOD_CHARTER",
            "housing-charter-request-signature": "OPEN_NEIGHBORHOOD_CHARTER_SIGNATURE_REQUEST",
            "housing-charter-confirm": "CREATE_NEIGHBORHOOD_RESULT",
            "housing-charter-confirmation-close": "CLOSE_CHARTER_CONFIRMATION_UI",
            "housing-charter-creation-close": "CLOSE_CREATE_CHARTER_NEIGHBORHOOD_UI",
            "housing-guild-neighborhood-creation-close": "CLOSE_CREATE_GUILD_NEIGHBORHOOD_UI",
            "housing-charter-sign": "ADD_NEIGHBORHOOD_CHARTER_SIGNATURE",
            "decor-grid-visibility": "HOUSING_DECOR_GRID_VISIBILITY_STATUS_CHANGED",
            "decor-grid-snap": "HOUSING_DECOR_GRID_SNAP_STATUS_CHANGED",
            "decor-free-placement": "HOUSING_DECOR_FREE_PLACE_STATUS_CHANGED",
            "decor-preview-enter": "HOUSING_DECOR_PREVIEW_STATE_CHANGED",
            "decor-preview-exit": "HOUSING_DECOR_PREVIEW_STATE_CHANGED",
            "decor-preview-delete": "HOUSING_DECOR_PREVIEW_LIST_UPDATED",
            "decor-place": "HOUSING_STORAGE_ENTRY_UPDATED HOUSING_STORAGE_UPDATED HOUSING_NUM_DECOR_PLACED_CHANGED",
            "decor-precision-submode": "HOUSING_DECOR_PRECISION_SUBMODE_CHANGED",
            "decor-commit-dye": "HOUSING_DECOR_CUSTOMIZATION_CHANGED",
            "decor-return-to-storage": "HOUSING_DECOR_REMOVED HOUSING_STORAGE_ENTRY_UPDATED HOUSING_NUM_DECOR_PLACED_CHANGED",
            "decor-destroy-from-storage": "HOUSING_STORAGE_ENTRY_UPDATED HOUSING_STORAGE_UPDATED",
            "decor-inspect-enter": "HOUSING_INSPECT_MODE_STATE_UPDATED",
            "decor-inspect-exit": "HOUSING_INSPECT_MODE_STATE_UPDATED",
            "decor-fixture-select": "HOUSING_SET_FIXTURE_RESPONSE",
            "decor-core-fixture-select": "HOUSING_SET_FIXTURE_RESPONSE HOUSING_CORE_FIXTURE_CHANGED",
            "decor-exterior-hide": "HOUSE_EXTERIOR_DECOR_HIDDEN_CHANGED",
            "decor-fixture-clear-selection": "HOUSING_FIXTURE_HOVER_CHANGED HOUSING_FIXTURE_POINT_SELECTION_CHANGED",
            "housing-layout-mode-failure": "HOUSE_EDITOR_MODE_CHANGE_FAILURE",
            "housing-layout-viewed-floor": "HOUSING_LAYOUT_VIEWED_FLOOR_CHANGED",
            "housing-layout-drag": "HOUSING_LAYOUT_DRAG_TARGET_CHANGED",
            "housing-layout-invalid-move": "HOUSING_LAYOUT_ROOM_MOVE_INVALID",
            "housing-layout-move": "HOUSING_LAYOUT_ROOM_MOVED",
            "housing-layout-remove-room": "HOUSING_LAYOUT_ROOM_REMOVED HOUSING_LAYOUT_ROOM_SELECTION_CHANGED",
            "housing-layout-floorplan": "HOUSING_LAYOUT_FLOORPLAN_SELECTION_CHANGED",
            "housing-layout-deselect-door": "HOUSING_LAYOUT_DOOR_SELECTION_CHANGED",
        }
        forever = {
            "housing-finder-ignore": "IGNORE_NEIGHBORHOOD_RESPONSE",
            "incoming-blueprints": "HOUSING_BLUEPRINTS_AVAILABILITY_CHANGED",
            "housing-blueprint-collection-failure": "HOUSING_BLUEPRINT_COLLECTION_FAILURE",
            "housing-blueprint-collection": "HOUSING_BLUEPRINT_COLLECTION_RECEIVED",
            "housing-blueprint-missing-contents": "HOUSING_BLUEPRINT_CONTENTS_FAILURE",
            "housing-blueprint-contents": "HOUSING_BLUEPRINT_CONTENTS_RECEIVED",
            "housing-blueprint-import-interior": "HOUSING_BLUEPRINT_IMPORT_STARTED HOUSING_BLUEPRINT_IMPORT_SUCCESS",
        }
        for operation in ("delete", "export", "rename", "import"):
            name = "HOUSING_BLUEPRINT_" + operation.upper()
            forever["housing-blueprint-" + operation + "-failure"] = name + "_FAILURE"
            if operation != "import":
                forever["housing-blueprint-" + operation] = name + "_SUCCESS"
        if client == "forever":
            checks.update(forever)
        else:
            for names in forever.values():
                for event in names.split():
                    self.assertNotIn(event, catalog["triggers"])
        for action, names in checks.items():
            for event in names.split():
                self.assertIn(action, catalog["triggers"].get(event, []), (client, event))
                self.assertEqual(event in catalog["inboundOnly"], action.startswith("incoming-"), event)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_event_catalog_is_separate_from_modeled_delivery(self):
        for client in ("era", "forever"):
            names = ["PLAYER_LOGIN", "PLAYER_LOGOUT", "BAG_UPDATE", "NO_SUCH_EVENT", "ACTIVE_COMBAT_CONFIG_CHANGED"]
            got = cov.probe(client, [("events", ev) for ev in names])
            self.assertEqual([got["events", ev][0] for ev in names],
                             ["modeled", "modeled", "catalog", "missing", "catalog" if client == "forever" else "missing"])
            result = cov.measure({"events": {name: [1, 1, 0] for name in names}}, client, got)
            events = result["categories"]["events"]
            self.assertEqual(events["answered"], 0.4)
            self.assertEqual(events["classes"]["measured"], 0)
            self.assertEqual(events["classes"]["catalog"], 2 if client == "forever" else 1)
            self.assertEqual(result["headline"]["weight"], 0)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_goto_is_missing_because_the_client_lua_rejects_it(self):
        import subprocess
        with tempfile.TemporaryDirectory() as d:
            names = os.path.join(d, "names.tsv")
            with open(names, "w") as f:
                f.write("lua\tgoto\nlua\tcoroutine\n")
            out = subprocess.run(["luajit", "tools/coverage_probe.lua", "era", names], cwd=os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                 check=True, capture_output=True, text=True).stdout
        rows = {l.split("\t")[1]: l.split("\t")[2] for l in out.splitlines() if l.startswith("lua\t")}
        self.assertEqual(rows["goto"], "missing")
        self.assertEqual(rows["coroutine"], "modeled")


class ProbeSourceTest(unittest.TestCase):
    def test_an_unclassified_source_tag_is_never_counted_as_modeled(self):
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "coverage_probe.lua"), encoding="utf-8") as f:
            text = f.read()
        self.assertNotIn('sourceClass(src) or "modeled"', text)
        self.assertNotIn('sourceClass(from[name]) or "modeled"', text)


class TargetTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_packaged_probe_has_no_errors_for_any_observed_headline_name(self):
        with open(cov.USAGE, encoding="utf-8") as f:
            usage = json.load(f)["usage"]
        env = dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
        for client in ("era", "forever"):
            with self.subTest(client=client):
                names = [(cat, name) for cat in cov.HEADLINE
                         for name, row in usage[client].get(cat, {}).items() if row[0] >= 1]
                self.assertTrue(names)
                answers = cov.probe(client, names, env=env)
                self.assertFalse(set(names) - answers.keys())
                errors = {key: source for key, (kind, source) in answers.items() if kind == "error"}
                self.assertFalse(errors, errors)


    @unittest.skipUnless(shutil.which("luajit") and os.environ.get("CT_UI_SOURCE_ALLOW_TESTS") == "1",
                         "requires explicit UI source checks")
    def test_configured_high_use_names_have_substantive_answers(self):
        with open(cov.USAGE, encoding="utf-8") as f:
            usage = json.load(f)["usage"]
        clients = [c for c in ("era", "forever") if os.environ.get("CT_UI_SOURCE_" + c.upper())]
        if not clients:
            self.skipTest("no configured UI source")
        for client in clients:
            with self.subTest(client=client):
                names = [(cat, name) for cat in cov.HEADLINE
                         for name, row in usage[client].get(cat, {}).items() if row[0] >= 3]
                self.assertTrue(names)
                empty = [("api", "ChatEdit_CustomTabPressed"), ("hooks", "ChatEdit_CustomTabPressed"),
                         ("tableMethods", "MapCanvasDataProviderMixin.OnShow"), ("tableMethods", "MapCanvasPinMixin.OnReleased")]
                dialog = ("tableMethods", "AddonDialogMixin.OnLoad")
                with open(os.path.join(cov.HERE, "clients", client + ".json"), encoding="utf-8") as f:
                    registrants = [key for key in cov.inventory_names(json.load(f))
                                   if key[1].startswith("SettingsRegistrar.registrants.#")]
                self.assertTrue(registrants)
                buttons = [("tableMethods", name + ".OnLoad") for name in
                           ("ModelSceneResetButtonMixin", "ModelScenelRotateButtonMixin")]
                answers = cov.probe(client, names + empty + [dialog] + registrants + buttons)
                for key in buttons:
                    self.assertEqual(tuple(answers[key]), ("defaulted", "verified stock error: ModelSceneControlButtonMixin.OnLoad"))
                self.assertEqual(tuple(answers[dialog]), ("defaulted", "client hook (nothing)"))
                for key in registrants:
                    self.assertEqual(tuple(answers[key]), ("modeled", "Blizzard UI Lua"), key)
                self.assertEqual([answers[k][0] for k in empty],
                                 ["defaulted", "modeled", "defaulted", "defaulted" if client == "era" else "modeled"])
                result = cov.target(usage[client], answers, 3)
                self.assertFalse(result["gaps"], result["gaps"][:5])


    def test_incomplete_shares_never_display_as_complete(self):
        self.assertEqual(cov.pct(1), "100.0%")
        self.assertEqual(cov.pct(0.9995), "<100%")
        self.assertLess(cov.measure({"api": {"A": [50000], "B": [1]}}, "era",
                           {("api", "A"): ("modeled", "test")})["headline"]["answered"], 1)


    def test_release_bar_counts_names_used_by_enough_families_and_only_modeled_or_measured(self):
        usage = {"api": {"A": [5, 5, 0], "B": [3, 3, 0], "C": [2, 2, 0]}, "events": {"E": [9, 9, 0]}}
        classes = {("api", "A"): ("modeled", ""), ("api", "B"): ("defaulted", "fake_typed.lua"), ("api", "C"): ("stub", "")}
        t = cov.target(usage, classes, 3)
        self.assertEqual(t["names"], 2)  # C is below the bar; events are not in the headline
        self.assertEqual(t["substantive"], 0.5)
        self.assertEqual([g[2] for g in t["gaps"]], ["B"])


class SeededTest(unittest.TestCase):
    parallel_methods = True

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_seed_surface_is_private_to_the_selected_client_and_required_when_supplied(self):
        import ct
        from pathlib import Path
        folder = Path(cs.ROOT) / "tests/fixtures/Seeded/SeedTests"
        with tempfile.TemporaryDirectory() as tmp:
            surfaces = ct.prepare_surfaces(tmp, ["era"])
            if not surfaces:
                self.skipTest("LuaJIT lacks string.buffer")
            self.assertFalse(Path(tmp, "forever.bin").exists())
            def exercise():
                return ct.addon_tests(folder, client="era", name="layout", jobs=1, surfaces=surfaces)
            self.assertTrue(exercise()["results"][0]["ok"])
            Path(tmp, "era.bin").unlink()
            self.assertFalse(exercise()["results"][0]["ok"])

    def test_a_fault_check_runs_at_the_level_of_the_clean_run(self):
        from unittest.mock import patch
        import ct
        levels = []
        def run(*args, level=None, **kw):
            levels.append(level)
            return {"builds": {}}
        with patch.dict(os.environ, CT_TEST_LEVEL="9"), patch.object(ct, "addon_tests", run):
            for shared in (None, 8):
                self.assertEqual(cs.exercise_control(".", "era", {}, {"builds": {}, "sharedLevel": shared}, None, ())[0], "wrong build")
        self.assertEqual(levels, [ct.default_level(), 8])

    def test_the_controls_name_their_level_and_ignore_the_author_s(self):
        from unittest.mock import patch
        import ct
        seen = []
        def run(*args, **kwargs):
            seen.append(kwargs["level"])
            raise ValueError("stop")
        with patch.dict(os.environ, CT_TEST_LEVEL="8"), patch.object(ct, "addon_tests", run), patch.object(ct, "prepare_surfaces", return_value=None), \
                patch.object(cs, "control_snapshots", return_value=dict.fromkeys(cs.CLIENTS)), self.assertRaisesRegex(ValueError, "stop"):
            cs.seeded_report(1)
        self.assertEqual(set(seen), {9})

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_seeded_report_requires_providers_for_the_control_and_each_fault(self):
        import threading
        from pathlib import Path
        from unittest.mock import patch
        import ct

        original = ct.addon_tests
        configured = os.path.realpath("/configured-era")
        env_lock = threading.Lock()
        root = Path(cs.ROOT)
        builds = {client: json.loads((root / "tools/clients" / (client + ".json")).read_text())["build"] for client in cs.CLIENTS}

        for missing_control in (True, False):
            with self.subTest(missing_control=missing_control):
                def run(folder, *, name=None, client=None, **kwargs):
                    if name is None:
                        # Use the standalone runner to supply actual control checks and events.
                        with env_lock, patch.dict(os.environ):
                            self.assertEqual(os.environ.get("CT_UI_SOURCE_ERA"), configured)
                            self.assertTrue("CT_UI_SOURCE_FOREVER" not in os.environ, "unselected source was inherited")
                            self.assertEqual(kwargs["require_ui_source"], {"era"})
                            os.environ.pop("CT_UI_SOURCE_ERA")
                            control = original(folder, client=client, **dict(kwargs, require_ui_source=()))
                        if not missing_control and client == "era":
                            control["uiSourceProviders"] = {"era": 42}
                        return control
                    self.assertEqual(os.environ.get("CT_UI_SOURCE_ERA"), configured)
                    self.assertTrue("CT_UI_SOURCE_FOREVER" not in os.environ, "unselected source was inherited")
                    self.assertEqual(kwargs["require_ui_source"], {"era"})
                    diagnostic = cs.SEEDS[name][2]
                    self.assertEqual(kwargs["check_scenarios"], {client: {name: []}})
                    return {
                        "uiSourceProviders": {"era": 0 if name == "layout" and not missing_control else 42}
                        if client == "era" else {},
                        "builds": {client: builds[client]},
                        "results": [dict(client=client, scenario=name, ok=False, failedCheck=diagnostic.split(":")[0],
                                         detail="check: " + diagnostic)],
                    }

                with patch.dict(os.environ, CT_UI_SOURCE_ERA="/configured-era", CT_UI_SOURCE_FOREVER="/ignored-forever"):
                    with patch.object(ct, "addon_tests", run):
                        report = cs.seeded_report(2, sources=("era",))
                    self.assertEqual(os.environ["CT_UI_SOURCE_FOREVER"], "/ignored-forever")
                self.assertFalse(report["ok"], report)
                era = report["clients"]["era"]
                self.assertEqual(era["source"], "missing")
                self.assertEqual(era["missed"], list(cs.SEEDS) if missing_control else ["layout"])
                self.assertEqual(era["cases"]["layout"], "missing UI source")
                self.assertEqual(report["clients"]["forever"]["source"], "skipped")
                self.assertTrue(cs.complete_seeds(report["clients"]["forever"]))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_both_clients_detect_every_defect_at_one_and_two_workers(self):
        from concurrent.futures import ThreadPoolExecutor

        def run(jobs):
            cmd = [sys.executable, cs.__file__, "seeded", "--jobs", str(jobs), "--local", "examples/HelloCT"]
            return json.loads(subprocess.check_output(cmd, cwd=cs.ROOT, env=dict(os.environ, CT_UI_SOURCE_ERA="/missing")))
        # Each CLI builds a private fixture tree. Compare the same complete reports.
        with ThreadPoolExecutor(2) as pool:
            one, two = pool.map(run, (1, 2))
        self.assertEqual(one, two)
        self.assertEqual(one["local"][0]["clients"]["era"]["passed"], 2)
        self.assertTrue(one["ok"], one)
        self.assertEqual(set(one["clients"]), {"era", "forever"})
        for client in one["clients"].values():
            self.assertEqual(client["source"], "skipped")
            self.assertEqual(client["expected"], 36)
            for name in ("search-result", "search-enter", "settled-report", "preview-reload", "preview-replaced", "disabled", "overlap", "background", "report-burst", "row-delay", "replacement", "resume", "item-cache", "pointer", "menu-close", "viewport", "recycled-row", "tooltip-lines", "combat", "combat-switch", "item-switch",
                         "power-cap", "gear-clear", "skill-index", "talent-preview", "aura-unit", "bag-hole", "aura-page"):
                self.assertEqual(client["cases"][name], "detected")
            self.assertEqual(client["executed"], 36)
            self.assertEqual(client["detected"], 36)
            self.assertEqual(client["missed"], [])
            self.assertEqual(client["confidence"]["interactions"], 16)
            self.assertIn("SeedDB", client["confidence"]["nilReads"])
            self.assertEqual(client["confidence"]["freshSavedReads"], ["SeedDB"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_seed_snapshots_match_static_providers_and_are_required_when_supplied(self):
        import ct
        from pathlib import Path
        root = Path(cs.ROOT)
        original = json.loads((root / "tools/clients/measured-gaps.json").read_text())["clients"]
        folder = root / "tests/fixtures/Seeded/SeedTests"
        with tempfile.TemporaryDirectory() as tmp:
            snapshots = ct.addon_snapshots(tmp, cs.CLIENTS)
            for client in cs.CLIENTS:
                snapshot = Path(snapshots[client])
                data = json.loads(snapshot.read_text())
                expected = original[client]
                groups = {key: expected["gaps"][key] for key in ("I6", "S3", "S4", "S5", "S13")
                          if key in expected["gaps"]}
                self.assertEqual(data, {"clients": {client: {"build": expected["build"], "gaps": groups}}})
                other = "forever" if client == "era" else "era"
                result = ct.addon_tests(folder, client=other, name="layout", jobs=1, static_snapshot=str(snapshot))
                self.assertFalse(result["results"][0]["ok"])
                self.assertIn("wrong static snapshot", result["results"][0]["detail"])
                snapshot.unlink()
                result = ct.addon_tests(folder, client=client, name="layout", jobs=1, static_snapshot=str(snapshot))
                self.assertFalse(result["results"][0]["ok"])
                self.assertIn("static snapshot", result["results"][0]["detail"])

    def test_control_snapshots_use_only_matching_builds(self):
        from pathlib import Path
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(cs.ROOT)
            bundle = json.loads((root / "tools/clients/measured-gaps.json").read_text())["clients"]
            builds = {client: row["build"] for client, row in bundle.items()}
            snapshots = cs.control_snapshots(tmp, builds)
            self.assertTrue(all(Path(path).is_file() for path in snapshots.values()))
            with unittest.mock.patch.dict(builds, forever="1.60.1.99999"):
                snapshots = cs.control_snapshots(tmp, builds)
                self.assertEqual(Path(snapshots["era"]).name, "era.json")
                self.assertIsNone(snapshots["forever"])
                # The explicit static runner guard still rejects a wrong-build override.
                self.assertEqual(json.loads(Path(tmp, "forever.json").read_text())["clients"]["forever"]["build"],
                                 bundle["forever"]["build"])

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_seed_workers_overlap_distinct_faults_and_keep_one_process_per_slot(self):
        import threading
        from pathlib import Path
        from unittest.mock import patch
        import ct

        original = ct.addon_tests
        barrier = threading.Barrier(3, timeout=10)
        baseline_barrier = threading.Barrier(2, timeout=10)
        base = (Path(cs.ROOT) / "tests/fixtures/Seeded/SeedTests/Core.lua").read_text(encoding="utf-8")
        workers = set()
        root = Path(cs.ROOT)
        gap_builds = json.loads((root / "tools/clients/measured-gaps.json").read_text())["clients"]
        builds = {client: json.loads((root / "tools/clients" / (client + ".json")).read_text())["build"] for client in cs.CLIENTS}

        def run(folder, *, jobs, name=None, client=None, **kwargs):
            snapshot = kwargs["static_snapshot"]
            if gap_builds[client]["build"] == builds[client]:
                self.assertEqual(Path(snapshot).name, client + ".json")
            else:
                self.assertIsNone(snapshot)
            if name is None:
                baseline_barrier.wait()
                controls = original(folder, client=client, jobs=jobs, **kwargs)
                # A correct defect diagnostic cannot rescue an incomplete clean event trace.
                if client == "era":
                    gear = next(r for r in controls["results"] if r["scenario"] == "gear-clear")
                    self.assertEqual(gear["matchedEvents"], [{"event": "PLAYER_EQUIPMENT_CHANGED", "source": "simulator"}] * 3)
                    gear["matchedEvents"].pop()
                else:
                    # The clean summary can be HIGH despite an approximate measurement.
                    aura = next(r for r in controls["results"] if r["scenario"] == "aura-page")
                    aura["fidelity"] = {"measuredCalls": {"Read": {"nearest": 1, "current": 1}}}
                return controls
            self.assertEqual(jobs, 1)
            self.assertIn(client, ("era", "forever"))
            self.assertIn("surfaces", kwargs)
            worker = threading.get_ident()
            if worker not in workers:
                workers.add(worker)
                barrier.wait()  # Only the first batch needs to overlap.
            before, after, diagnostic = cs.SEEDS[name]
            self.assertEqual((folder / "Core.lua").read_text(encoding="utf-8"), base.replace(before, after))
            result_client = "era" if name == "layout" and client == "forever" else client
            # A wrong-build result also cannot fill a current-build slot.
            build = "wrong" if name == "scroll" and client == "forever" else builds[client]
            return {"builds": {client: build}, "results": [dict(client=result_client, scenario=name, ok=False,
                                                               failedCheck=diagnostic.split(":")[0], detail="check: " + diagnostic)]}

        with patch.object(ct, "addon_tests", run):
            report = cs.seeded_report(3)
        self.assertFalse(report["ok"], report)
        self.assertEqual(report["clients"]["forever"]["missed"], ["scroll", "aura-page", "layout"])
        self.assertEqual(report["clients"]["forever"]["cases"]["aura-page"], "invalid control")
        self.assertEqual(report["clients"]["forever"]["cases"]["scroll"], "wrong build")
        self.assertEqual(report["clients"]["era"]["missed"], ["gear-clear"])
        self.assertEqual(report["clients"]["era"]["cases"]["gear-clear"], "invalid control")
        self.assertEqual(len(workers), 3)
        for stats in report["clients"].values():
            self.assertEqual(list(stats["cases"]), list(cs.SEEDS))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_an_addon_error_copying_the_diagnostic_is_not_a_detected_fault(self):
        import ct
        from pathlib import Path
        diagnostic = cs.SEEDS["layout"][2]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "addons"
            shutil.copytree(Path(cs.ROOT) / "tests/fixtures/Seeded", root)
            folder = root / "SeedTests"
            core = folder / "Core.lua"
            source = core.read_text()
            for code, expected in (('error("' + diagnostic + '")', "wrong diagnostic"),
                                   (source.replace("8, -12", "8, table.freeze({12})[1]"), "unsupported evidence"),
                                   (source.replace("8, -12", "8, 12"), "detected")):
                core.write_text(code)
                run = ct.addon_tests(folder, client="era", name="layout", check_scenarios=True, fail_on_error=True)
                self.assertEqual(cs.verdict("verified", run["results"], "layout", diagnostic), expected, run["results"])

    def test_broken_controls_and_unrelated_errors_are_not_detection(self):
        diagnostic = "top offset: expected -12, got 12"
        bad = {"scenario": "layout", "ok": False, "failedCheck": "top offset", "detail": "threw test.lua:42: " + diagnostic}
        self.assertEqual(cs.verdict("failed", [bad], "layout", diagnostic), "invalid control")
        self.assertEqual(cs.verdict("unverified", [bad], "layout", diagnostic), "invalid control")
        self.assertEqual(cs.verdict("verified", [bad], "layout", diagnostic), "detected")
        def measured(**counts):
            return dict(bad, fidelity={"measuredCalls": {"Read": counts}})
        for row in (measured(exact=1, stale=1), measured(derived=1, unknown=1), measured(exact=1, current=1, redacted=1),
                    measured(nearest=1, current=1), measured(exact=2, current=1), dict(bad, fidelity={"guessedKeys": ["row"]})):
            self.assertEqual(cs.verdict("verified", [row], "layout", diagnostic), "unsupported evidence")
        self.assertEqual(cs.verdict("verified", [measured(exact=1, derived=1, current=2)], "layout", diagnostic), "detected")
        for rows in ([], [bad, bad], [dict(bad, failedCheck=None)], [dict(bad, failedCheck="left offset")], [dict(bad, scenario="scroll")], [dict(bad, detail="load error")],
                     [dict(bad, detail="top offset: expected -12, got 0")]):
            self.assertNotEqual(cs.verdict("verified", rows, "layout", diagnostic), "detected")
        self.assertEqual(cs.verdict("verified", [dict(bad, ok=True)], "layout", diagnostic), "survived")


class SeedCacheTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = tmp.name
        for top in ("tools", "tests", "CheckThat"):
            os.makedirs(os.path.join(self.root, top))
        self.write("tools/a.py", "a")
        self.luajit = self.write("luajit", "bin")
        self.cache = os.path.join(self.root, "cache")
        client = dict(complete=True)
        self.report = dict(ok=True, clients={c: dict(client) for c in cs.CLIENTS})
        self.run_seeds = mock.Mock(side_effect=lambda *a, **k: json.loads(json.dumps(self.report)))
        self.version = b"LuaJIT 2.1"
        for patch in (mock.patch.object(cs, "ROOT", self.root), mock.patch.object(cs, "seeded_report", self.run_seeds),
                      mock.patch.object(cs, "complete_seeds", lambda stats: stats.get("complete") is True),
                      mock.patch.object(cs.shutil, "which", lambda name: self.luajit),
                      mock.patch.object(cs.subprocess, "check_output", lambda *a, **k: self.version),
                      mock.patch.dict(os.environ, XDG_CACHE_HOME=self.cache, CT_FRESH_CONTROLS="")):
            patch.start()
            self.addCleanup(patch.stop)

    def write(self, rel, text):
        path = os.path.join(self.root, rel)
        with open(path, "w") as f:
            f.write(text)
        return path

    def runs(self, **kwargs):
        before, err = self.run_seeds.call_count, io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(cs.cached_seeded_report(1, **kwargs), self.report)
        ran = self.run_seeds.call_count - before
        self.assertEqual("reused a passing" in err.getvalue(), not ran)
        return ran

    def entries(self):
        folder = os.path.join(self.cache, "checkthat", "seeded")
        return [os.path.join(folder, n) for n in os.listdir(folder)] if os.path.isdir(folder) else []

    def test_reuses_until_an_input_changes(self):
        self.assertEqual((self.runs(), self.runs()), (1, 0))
        if os.name != "nt":  # Windows has no such mode
            self.assertEqual(os.stat(self.entries()[0]).st_mode & 0o777, 0o600)
        self.write("tools/a.py", "b")
        self.assertEqual((self.runs(), self.runs()), (1, 0))
        self.write("tests/new.lua", "")
        self.assertEqual(self.runs(), 1)
        for pin in ("one", "two"):
            kwargs = dict(sources=("era",), pins=dict(era=pin))
            self.assertEqual((self.runs(**kwargs), self.runs(**kwargs)), (1, 0))
        self.version = b"LuaJIT 2.2"
        self.assertEqual(self.runs(), 1)
        self.write("luajit", "other binary")
        self.assertEqual(self.runs(), 1)
        self.assertEqual(len(self.entries()), cs.SEED_CACHE_KEEP)

    def test_never_stores_a_failing_or_incomplete_result(self):
        self.report["ok"] = False
        self.assertEqual((self.runs(), self.runs()), (1, 1))
        self.report["ok"] = True
        self.report["clients"]["forever"]["complete"] = False
        self.assertEqual((self.runs(), self.runs()), (1, 1))
        self.assertEqual(self.entries(), [])

    def test_ignores_a_corrupt_or_failing_entry(self):
        self.runs()
        for text in ("{", "[]", '{"ok": true}', json.dumps(dict(self.report, ok=False))):
            with open(self.entries()[0], "w") as f:
                f.write(text)
            self.assertEqual((self.runs(), self.runs()), (1, 0), text)

    def test_does_not_store_when_the_toolkit_changes_during_the_run(self):
        def change(*args, **kwargs):
            self.write("tools/a.py", "changed")
            return self.report
        self.run_seeds.side_effect = change
        self.runs()
        self.assertEqual(self.entries(), [])

    def test_fresh_controls_and_unwritable_cache(self):
        self.runs()
        with mock.patch.dict(os.environ, CT_FRESH_CONTROLS="1"):
            self.assertEqual(self.runs(), 1)
        with mock.patch.dict(os.environ, XDG_CACHE_HOME=self.luajit):
            self.assertEqual((self.runs(), self.runs()), (1, 1))


if __name__ == "__main__":
    unittest.main()
