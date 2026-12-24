#!/usr/bin/env python3
"""Coverage report (#394): how much of what addons commonly use the newest offline fake client answers.

Reads the usage ranking of the corpus scan (tools/clients/usage.json, tools/corpus_scan.py) and asks the fake client
(tools/coverage_probe.lua) how it answers each name. Each name is weighted by the number of addon families that use it.

  python3 tools/coverage.py                 # both clients: summary, top uncovered names, and the change since the last run
  python3 tools/coverage.py --client era --top 40
  python3 tools/coverage.py --inventory     # also write every census API and its implementation to CSV
  python3 tools/coverage.py --check-base DIR  # compare standalone APIs with a trusted base checkout

Classes: modeled (keeps state or behaves), measured (census, harvest or recordings), defaulted (a chosen or typed default),
stub (answers nothing), missing (the fake client lacks the name), catalog (event name only). "Answered" is modeled + measured + defaulted.
A name the probe could not classify (class "error" or "unknown") counts as a stub, and the report warns. A source ending in
"(nothing)" is a function answered with nothing on purpose (class defaulted). The report shows three shares of the calls:
substantive (modeled + measured), defaulted (without the nothing ones) and nothing on purpose.
The result goes to build/coverage/<client>.json; the previous one becomes the baseline for the diff.
"""
import argparse
import csv
from collections import Counter
import json
import os
import re
import subprocess
import sys
import tempfile

import ct

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
USAGE = os.path.join(HERE, "clients", "usage.json")
OUT = os.path.join(ROOT, "build", "coverage")
ANSWERED = ("modeled", "measured", "defaulted")
CLASSES = ANSWERED + ("stub", "missing", "catalog", "partial")
# The categories the headline number weighs: what an addon calls or reads. Events, scripts, XML and Lua features are reported
# beside it (a test fires an event or runs a script; XML and Lua features are not names the fake client answers).
HEADLINE = ("api", "cApi", "widgetMethods", "hooks", "frames", "tables", "templates", "enums", "values", "strings")
# The calls an addon makes: the stricter number, since values and strings come whole from the census.
CALLS = ("api", "cApi", "widgetMethods")


def load_env():
    """Fill unset variables from CT_ENV, ./.ct.env and ~/.checkthat.env (the files tools/ct.py reads), so CT_UI_SOURCE_ERA and
    CT_UI_SOURCE_FOREVER reach the probe: with a local Blizzard UI source the report counts what its Lua answers (#157)."""
    for p in (os.environ.get("CT_ENV"), os.path.join(os.getcwd(), ".ct.env"), os.path.expanduser("~/.checkthat.env")):
        if not p or not os.path.isfile(p):
            continue
        with open(p, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, val = line.split("=", 1)
                key = key.strip()
                if key.startswith("export "):
                    key = key[7:].strip()
                if key:
                    os.environ.setdefault(key, os.path.expanduser(val.strip().strip("\"'")))

def probe(client, names, *, root=ROOT, env=None, ui_files=None):
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as f:
        for cat, name in names:
            f.write("%s\t%s\n" % (cat, name))
        path = f.name
    try:
        args = ["luajit", os.path.join(HERE, "coverage_probe.lua"), client, path]
        if ui_files is not None:
            args.append("--ui-files")
        out = subprocess.run(args,
                             cwd=root, env=env, check=True, stdout=subprocess.PIPE, text=True).stdout
    finally:
        os.unlink(path)
    result = {}
    for line in out.splitlines():
        parts = line.split("\t")
        if ui_files is not None and parts[0] == "@ui":
            ui_files[parts[2]] = parts[1]
        elif len(parts) >= 3:
            result[(parts[0], parts[1])] = (parts[2], parts[3] if len(parts) > 3 else "")
    return result


def inventory_names(surface):
    names = {("api", name) for name in surface["functions"]}
    names.update(("cApi", ns + "." + name) for ns, methods in surface["namespaces"].items() for name in methods)
    names.update(("widgetMethods", name) for methods in surface["widgets"].values() for name in methods)
    for group in ("tables", "keyed", "nested"):
        names.update(("tableMethods", path + "." + name) for path, fields in surface.get(group, {}).items()
                     for name, kind in fields.items() if kind == "function")
    return names


def choice_inventory(client, root):
    # Older Forever captures included Blizzard_PlayerChoice at login.
    choice = os.path.join(root, "tools", "clients", "player-choice.json")
    if client != "forever" or not os.path.isfile(choice):
        return set()
    with open(choice, encoding="utf-8") as f:
        return {("tableMethods", owner + "." + method)
                for owner, methods in json.load(f).items() for method in methods}


def standalone_inventory(client, root, *, choices=None):
    with open(os.path.join(root, "tools", "clients", client + ".json"), encoding="utf-8") as f:
        names = inventory_names(json.load(f))
    if not names:
        raise ValueError(f"{client}: empty API inventory in {root}")
    names.update(choice_inventory(client, root) if choices is None else choices)
    classes = probe(client, sorted(names), root=root, env=dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER=""))
    for key in names:
        if key not in classes:
            raise ValueError(f"{client}: no probe result for {key} in {root}")
    return {key: classes[key][0] for key in names}


def inventory_losses(before, after):
    rank = {"missing": 0, "stub": 1, "defaulted": 2, "modeled": 3, "measured": 3}
    return sorted(key for key in before.keys() | after.keys()
                  if after.get(key) not in rank or rank[after[key]] < rank.get(before.get(key), 0))


# Only reviewed feature-specific actions and UI. Shared APIs and availability
# checks still need to reproduce the disabled state.
FEATURE_PATHS = {
    # Camelot checks Hardcore and guild leadership before showing this dialog.
    "C_GameRules.IsHardcoreActive": (
        r"StaticPopupDialogs\.HARDCORE_DEATH_GUILD_HANDOFF\."
        r"(EditBoxOnEnterPressed|EditBoxOnTextChanged|OnAccept|OnShow|OnUpdate)"),
    # EndOfMatchType has only None and Plunderstorm. The area provider and
    # slot matcher require the WoWLabs scripts. Shared widgets still handle clicks.
    "C_GameRules.IsPlunderstorm": (
        r"C_EndOfMatchUI\.GetEndOfMatchDetails|C_WorldLootObject\.DoesSlotMatchInventoryType|"
        r"C_WowLabsDataManager\.(GetConfirmedWoWLabsArea|GetWoWLabsAreaInfo|SelectWoWLabsArea|"
        r"QuerySelectedWoWLabsArea|QueryWoWLabsAreaInfo|PushCircleInfoToLua)"),
    "C_LFGInfo.IsLFDEnabled": r"GetLFDChoiceOrder|DungeonAppearsInRandomLFD",
    # RaidFinder selects the suggested raid. Shared lock, role and queue
    # operations still have consumers outside the raid finder.
    "C_LFGInfo.IsLFREnabled": r"GetLFRChoiceOrder|GetBestRFChoice",
    "C_ClubFinder.IsEnabled": (
        r"ClubFinder\w+|ClubFinder\w+\.\w+|ClubLookingForDropdownMixin\.\w+|"
        r"ClubsRecruitmentDialogMixin\.\w+|GetClubFinderLink|ToggleGuildFinder|"
        r"StaticPopupDialogs\.ADD_GUILDMEMBER_WITH_FINDER_LINK\.OnExtraButton|"
        r"CommunitiesGuildFinderFrameFindAGuildButton_OnClick"),
    "C_GuildBank.IsGuildBankEnabled": r"GuildBankTabPermissionsTab_OnClick|GuildBankFrame_LoadUI|BuyGuildBankTab",
    # Communities queries recipes on guild selection even without the profession column.
    "C_TradeSkillUI.IsGuildTradeSkillsEnabled": (
        r"(Collapse|Expand)GuildTradeSkillHeader|SetGuildTradeSkill(Category|ItemName)Filter|"
        r"SortGuildTradeSkill|ViewGuildRecipes"),
    "C_GuildInfo.AreGuildEventsEnabled": r"CommunitiesCalendarButtonMixin\.On(Click|Enter|Leave)",
    "C_GuildInfo.IsGuildReputationEnabled": r"CommunitiesGuild(FactionBar|RewardsFrame)Mixin\.\w+",
    "C_AchievementInfo.AreGuildAchievementsEnabled": (
        r"GuildAchievementPointDisplayMixin\.\w+|GetGuildAchievement(Members|MemberInfo|NumMembers)"),
    "C_RecentAllies.IsSystemSupported": (
        r"UnitPopupRecentAlly(Note|Pin)ButtonMixin\.\w+|C_RecentAllies\.(SetRecentAlly(Note|Pinned)|"
        r"TryRequestRecentAlliesData|SearchRecentAllies)"),
    "C_RecruitAFriend.IsSystemSupported": (
        r"RecruitAFriend\w+Mixin\.\w+|RecruitAFriend_Try\w+|C_RecruitAFriend\.(ClaimActivityReward|"
        r"ClaimNextReward|GenerateRecruitmentLink|RemoveRAFRecruit|RequestUpdatedRecruitmentInfo)"),
    "C_RaidLocks.IsRaidLockExtendFeatureEnabled": r"SetSavedInstanceExtend|RaidInfoExtendButton_OnClick|SocialUIRaidInfoExtendMixin\.\w+",
    "C_Mail.IsCODEnabled": r"SendMailCODButtonMixin\.On(Enter|Leave)",
    "C_MerchantFrame.IsSellAllJunkEnabled": r"MerchantFrame_OnSellAllJunkButtonConfirmed|C_MerchantFrame\.SellAllJunkItems",
    "C_PvP.IsWarModeFeatureEnabled": r"C_PvP\.(SetWarModeDesired|ToggleWarMode)",
    "C_PlayerInfo.IsTradingPostAvailable": (
        r"C_PerksProgram\.(RequestCartCheckout|RequestPurchase|RequestRefund|SetFrozenPerksVendorItem|"
        r"ClearFrozenPerksVendorItem)|"
        # GameTutorials registers watchers even when the vendor is unavailable.
        r"Class_PerksProgram(FreezeItemWatcher|OverwriteFrozenItemWatcher|ProductSelectedWatcher|ProductPurchased)"
        r"\.__instanceDict\.(OnPerkProgramFrameShow|OnPerkProgramFrameHide|OnProductFrozen|"
        r"OnPerksProductSelected|OnProductPurchased|ShowHelpTip|TryShowHelptip)"),
}


def gate_value(build, capture, gate):
    if build and capture.get("build") == build:
        values = [group[gate] for group in capture.values() if isinstance(group, dict) and gate in group]
        if len(values) == 1 and isinstance(values[0], list) and len(values[0]) == 1:
            return values[0][0]


def deferred_features(build, names, capture):
    if not build or capture.get("build") != build:
        return {}
    deferred = {}
    for gate, pattern in FEATURE_PATHS.items():
        if gate_value(build, capture, gate) is not False:
            continue
        match = re.compile(pattern).fullmatch
        for cat, name in names:
            if cat not in ("api", "cApi", "tableMethods") or not match(name):
                continue
            # Hidden frames can still initialize, receive events and test visibility.
            if cat == "tableMethods" and name.rsplit(".", 1)[-1].startswith((
                    "OnLoad", "OnEvent", "OnHide", "Is", "Should", "Can", "UpdateEnabled", "SetEnabled")):
                continue
            deferred[cat, name] = gate
    return deferred


# Only feature-specific callbacks. Shared queue and calendar signals stay active.
EVENT_GATES = {
    # DeathAlert and EndOfMatchUI. Shared death and mode transitions remain visible.
    "C_GameRules.IsHardcoreActive": ("HARDCORE_DEATHS",),
    "C_GameRules.IsPlunderstorm": ("SHOW_END_OF_MATCH_UI",),
    # EngravingInfoDocumentation. Class resource runes have separate callbacks.
    "C_Engraving.IsEngravingEnabled": ("RUNE_UPDATED",),
    "C_ChallengeMode.IsChallengeModeEnabled": (
        "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET",
        "CHALLENGE_MODE_DEATH_COUNT_UPDATED", "CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN",
        "CHALLENGE_MODE_KEYSTONE_SLOTTED", "CHALLENGE_MODE_COMPLETED_REWARDS",
        "CHALLENGE_MODE_LEADERBOARD_RESULT", "CHALLENGE_MODE_LEADERS_UPDATE", "CHALLENGE_MODE_MAPS_UPDATE",
        "CHALLENGE_MODE_LEAVER_TIMER_ENDED", "CHALLENGE_MODE_LEAVER_TIMER_STARTED",
        "CHALLENGE_MODE_MEMBER_INFO_UPDATED", "CHALLENGE_MODE_NEW_RECORD"),
    # MoneyFrame also registers money and log updates for shared cash-flow displays.
    "C_GuildBank.IsGuildBankEnabled": (
        "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED",
        "GUILDBANK_ITEM_LOCK_CHANGED", "GUILDBANK_TEXT_CHANGED", "GUILDBANK_UPDATE_TABS", "GUILDBANK_UPDATE_TEXT"),
    # CommunitiesFrame handles ENABLED_OR_DISABLED even while the finder is unavailable.
    "C_ClubFinder.IsEnabled": (
        "CLUB_FINDER_CLUB_LIST_RETURNED", "CLUB_FINDER_APPLICANT_INVITE_RECIEVED",
        "CLUB_FINDER_APPLICATIONS_UPDATED", "CLUB_FINDER_CAN_WHISPER_APPLICANT", "CLUB_FINDER_CLUB_REPORTED",
        "CLUB_FINDER_COMMUNITY_OFFLINE_JOIN", "CLUB_FINDER_GUILD_REALM_NAME_UPDATED",
        "CLUB_FINDER_LINKED_CLUB_RETURNED", "CLUB_FINDER_MEMBERSHIP_LIST_CHANGED",
        "CLUB_FINDER_PLAYER_PENDING_LIST_RECIEVED", "CLUB_FINDER_POST_UPDATED",
        "CLUB_FINDER_RECRUITMENT_POST_RETURNED", "CLUB_FINDER_RECRUITS_UPDATED", "CLUB_FINDER_RECRUIT_LIST_CHANGED"),
    "C_RecentAllies.IsSystemSupported": (
        "LET_RECENT_ALLIES_SEE_LOCATION_SETTING_UPDATED", "RECENT_ALLIES_CACHE_UPDATE",
        "RECENT_ALLIES_DATA_READY", "RECENT_ALLY_DATA_UPDATED"),
    "C_RecruitAFriend.IsSystemSupported": ("RAF_INFO_UPDATED", "RAF_REWARD_CLAIM_FAILED", "RAF_SYSTEM_INFO_UPDATED"),
    "C_EncounterWarnings.IsFeatureAvailable": ("ENCOUNTER_WARNING",),
    "C_EncounterTimeline.IsFeatureAvailable": (
        "ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED",
        "ENCOUNTER_TIMELINE_EVENT_COLOR_CHANGED", "ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED",
        "ENCOUNTER_TIMELINE_EVENT_BLOCK_STATE_CHANGED", "ENCOUNTER_TIMELINE_EVENT_HIGHLIGHT",
        "ENCOUNTER_TIMELINE_EVENT_TRACK_CHANGED", "ENCOUNTER_TIMELINE_LAYOUT_UPDATED",
        "ENCOUNTER_TIMELINE_VIEW_ACTIVATED", "ENCOUNTER_TIMELINE_VIEW_DEACTIVATED"),
    "C_PvP.IsWarModeFeatureEnabled": ("WAR_MODE_STATUS_UPDATE",),
    "C_PlayerInfo.IsTradingPostAvailable": (
        "PERKS_PROGRAM_CURRENCY_REFRESH", "PERKS_PROGRAM_ADD_PENDING_SHOP_ITEM",
        "PERKS_PROGRAM_REMOVE_PENDING_SHOP_ITEM", "PERKS_PROGRAM_OPEN", "PERKS_PROGRAM_CLOSE",
        "PERKS_PROGRAM_DATA_SPECIFIC_ITEM_REFRESH", "PERKS_PROGRAM_PURCHASE_CART_SUCCESS",
        "PERKS_PROGRAM_PURCHASE_SUCCESS", "PERKS_PROGRAM_REFUND_SUCCESS", "PERKS_PROGRAM_SET_FROZEN_ITEM"),
}


def event_gaps(build, missing, capture, measured):
    deferred = {}
    for gate, events in EVENT_GATES.items():
        # Timeline and engraving availability use exact zero-argument samples.
        # IsFeatureEnabled alone may reflect a player preference.
        if gate in measured:
            sample = measured[gate].get("")
            if (not build or not isinstance(sample, dict) or sample.get("build") != build
                    or type(sample.get("n")) is not int or sample["n"] != 1
                    or not isinstance(sample.get("v"), dict) or set(sample["v"]) != {"1"}
                    or sample["v"]["1"] is not False
                    or any(gate in group for group in capture.values() if isinstance(group, dict))):
                continue
        elif gate_value(build, capture, gate) is not False:
            continue
        deferred.update((name, gate) for name in events if name in missing)
    restriction = "C_CombatLog.IsCombatLogRestricted"
    restricted = {name: restriction for name in ("COMBAT_LOG_EVENT", "COMBAT_LOG_EVENT_UNFILTERED")
                  if name in missing and gate_value(build, capture, restriction) is True}
    return {"active": [n for n in missing if n not in deferred and n not in restricted],
            "deferredBy": deferred, "restrictedBy": restricted}


def verified_loads(client, path, keys):
    """Keep post-load dispatch evidence separate from the startup provider."""
    key = ("api", "MacroFrame_SaveMacro")
    if client != "era" or key not in keys:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        toc = os.path.join(folder, "Probe.toc")
        with open(toc, "w") as stream:
            stream.write("## Interface: 11509\n")
        output = subprocess.check_output(["luajit", "tools/coverage_lod.lua", toc], cwd=ROOT, text=True,
                                         env=dict(os.environ, CT_UI_SOURCE_ERA=str(path)))
    if output.splitlines() != ["Blizzard_MacroUI\tMacroFrame_SaveMacro\tEditMacro"]:
        raise ValueError("Era MacroFrame_SaveMacro dispatch was not verified")
    return {key: "Blizzard_MacroUI -> EditMacro"}


def active_gaps(inventory, classes, deferred, verified=()):
    gaps = {}
    empty = {"client hook (nothing)": "clientHook", "blizzard-ui (nothing)": "emptyBlizzardLua"}
    for key in inventory:
        cls, source = classes.get(key, ("unknown", "no probe result"))
        if key not in deferred and cls not in ("modeled", "measured"):
            kind = empty.get(source, cls)
            if kind == "emptyBlizzardLua" and cls == "defaulted" and key in verified:
                kind = "verifiedAfterLoad"
            if cls == "defaulted" and source.startswith("verified stock error: "):
                kind = "verifiedStockError"
            gaps.setdefault(kind, Counter())[key[0]] += 1
    return gaps


def gap_work(gaps):
    totals = {kind: sum(counts.values()) for kind, counts in gaps.items()}
    hooks = totals.pop("clientHook", 0)
    empty = totals.pop("emptyBlizzardLua", 0)
    verified = totals.pop("verifiedAfterLoad", 0)
    stock_errors = totals.pop("verifiedStockError", 0)
    other = sum(totals.values())
    return {"confirmedHooks": hooks, "verifiedAfterLoad": verified, "verifiedStockErrors": stock_errors,
            "reviewEmpty": empty, "otherGaps": other, "unresolved": empty + other}


# Only reviewed providers. An unmarked model makes no claim about outcomes.
with open(os.path.join(HERE, "model-scopes.json"), encoding="utf-8") as scopes:
    MODEL_SCOPES = json.load(scopes)


def write_inventory(path, surface, names, classes, usage, deferred=None, scope_counts=None):
    deferred = deferred or {}
    totals = {"calls": Counter(), "tableMethods": Counter()}
    reviewed = {(cat, name, source): scope for client, source, cat, scope, paths in MODEL_SCOPES
                if client in ("both", surface["client"]) for name in paths.split()}
    counts = {"active": Counter(), "deferred": Counter()}
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["client", "build", "category", "name", "class", "source", "addonFamilies", "deferredBy", "modelScope", "hookCandidateFamilies"])
        for cat, name in sorted(names):
            cls, source = classes.get((cat, name), ("unknown", "no probe result"))
            totals["calls" if cat in CALLS else "tableMethods"][cls] += 1
            families = (usage.get(cat, {}).get(name, [0])[0] if cat in CALLS
                        else usage.get("tableCalls", {}).get(name, [""])[0])
            candidates = usage.get("hookCandidates", {}).get(name, [""])[0] if cat == "api" else ""
            gate = deferred.get((cat, name), "")
            scope = reviewed.get((cat, name, source), "") if cls == "modeled" else ""
            if scope:
                counts["deferred" if gate else "active"][scope] += 1
            writer.writerow([surface["client"], surface["build"], cat, name, cls, source, families, gate, scope, candidates])
    if scope_counts is not None:
        scope_counts.update(counts)
    return totals


def write_revision_evidence(out, captures):
    """Keep census membership, offline implementation and live observations independent."""
    columns = ["category", "name"]
    inventories, evidence = {}, {}
    for client, (build, capture) in captures.items():
        columns.extend(client + suffix for suffix in ("Build", "Census", "Class", "Probe", "Live", "DeferredBy"))
        with open(os.path.join(out, client + "-inventory.csv"), newline="", encoding="utf-8") as stream:
            rows = inventories[client] = {}
            for row in csv.DictReader(stream):
                if row["client"] != client or row["build"] != build:
                    raise ValueError(f"{client}: inventory does not match {build}")
                rows[row["category"], row["name"]] = (row["class"], row["deferredBy"], row.get("modelScope", ""))
        results = evidence[client] = {}
        if not build or capture.get("build") != build:
            continue
        for status, group in capture.items():
            if not isinstance(group, dict):
                continue
            for name, value in group.items():
                if name in results:
                    raise ValueError(f"{client}: duplicate CTProbe result for {name}")
                results[name] = (status, json.dumps(value, separators=(",", ":")))
    with open(os.path.join(out, "revision-evidence.csv"), "w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream)
        writer.writerow(columns + [client + "ModelScope" for client in captures])
        for key in sorted(set().union(*inventories.values())):
            cat, name = key
            fields = [cat, name]
            scopes = []
            for client, (build, capture) in captures.items():
                cls, gate, scope = inventories[client].get(key, ("", "", ""))
                scopes.append(scope)
                query = "Frame." + name if cat == "widgetMethods" else name
                status, value = evidence[client].get(query, ("unobserved", ""))
                if not build or capture.get("build") != build:
                    status = "build-mismatch"
                fields.extend((build, "present" if cls else "absent", cls, status, value, gate))
            writer.writerow(fields + scopes)


def event_rows(surface):
    limit = int(os.environ.get("CT_TIME_LIMIT") or 0) or None
    cmd = ["luajit", "tools/coverage_events.lua", str(surface["interface"])]
    try:
        run = subprocess.run(cmd, cwd=ROOT, text=True, stdout=subprocess.PIPE, check=True, timeout=limit)
    except subprocess.TimeoutExpired as exc:
        raise ValueError(f"{' '.join(cmd[1:])} took more than the limit of {limit} seconds") from exc
    return run.stdout.splitlines()


def passive_events(client):
    names = {"CANCEL_PLAYER_COUNTDOWN", "PLAYER_SOFT_INTERACT_CHANGED", "UNIT_SPELLCAST_CHANNEL_STOP",
             "UNIT_SPELLCAST_EMPOWER_STOP", "UPDATE_EXPANSION_LEVEL"}
    names.update({"ACCOUNT_MONEY", "SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE"}
                 if client == "era" else {"PLAYERBANKBAGSLOTS_CHANGED"})
    return names


def compare_event_types(client, samples, rows):
    """Compare whole tuples. A signature match says nothing about the native trigger."""
    names = passive_events(client)
    if not isinstance(samples, dict) or not samples or not names.issuperset(samples):
        raise ValueError("No usable event samples for this client")
    simulated = {name: set() for name in names}
    for line in rows:
        trigger, event, count, types = line.split("\t")
        if event in names and not trigger.startswith("incoming-"):
            simulated[event].add(count + ":" + types)
    allowed = {"nil", "boolean", "number", "string", "table", "function", "userdata", "thread", "secret"}
    report = {name: {} for name in names}
    for name, signatures in samples.items():
        if not isinstance(signatures, dict) or not 1 <= len(signatures) <= 16:
            raise ValueError("Invalid event sample group")
        for key, count in signatures.items():
            arity, sep, tail = key.partition(":")
            fields = tail.split(",") if tail else []
            if (not sep or arity != str(len(fields)) or len(fields) > 8 or not allowed.issuperset(fields)
                    or type(count) is not int or count < 1):
                raise ValueError("Invalid event signature or count")
            report[name][key] = ("opaque" if "secret" in fields else "matched" if key in simulated[name]
                                 else "different" if simulated[name] else "unmodeled")
    return report


def compare_event_session(client, window, rows):
    """Only compare the latest listening window. A nearby stock event is context only."""
    targets = passive_events(client)
    related = ({"PLAYER_MONEY", "QUEST_WATCH_UPDATE", "PLAYER_PVP_KILLS_CHANGED", "PLAYER_PVP_RANK_CHANGED"}
               if client == "era" else {"BANK_TABS_CHANGED"})
    registered, controls = window["registered"], window["controls"]
    samples, dropped = window["samples"], window["dropped"]
    if samples == []:  # the saved-variable reader encodes an empty Lua table as []
        samples = {}
    if (not isinstance(registered, dict) or registered.keys() != targets | related
            or any(type(flag) is not bool for flag in registered.values())
            or not isinstance(controls, dict) or controls.keys() != related
            or any(type(n) is not int or n < 0 or (n and not registered[k]) for k, n in controls.items())
            or type(dropped) is not int or dropped < 0 or not isinstance(samples, dict)
            or any(not registered.get(k) for k in samples)):
        raise ValueError("Invalid passive event session")
    events = compare_event_types(client, samples, rows) if samples else {name: {} for name in targets}
    listeners = {name: "unavailable" if not ok else "observed" if samples.get(name) or controls.get(name) else "quiet"
                 for name, ok in registered.items()}
    return dict(events=events, listeners=listeners, samples=samples, controls=controls, dropped=dropped)


def event_delivery(client, usage, *, inventory=False):
    """Count each used event once even when several simulator actions reach the fixture."""
    with open(os.path.join(HERE, "clients", client + ".json"), encoding="utf-8") as f:
        surface = json.load(f)
    rows = event_rows(surface)
    weights = {name: row[0] for name, row in usage.items() if row[0]}
    with open(os.path.join(HERE, "events", client + ".json"), encoding="utf-8") as f:
        manifest = json.load(f)
    report = _event_report(client, surface, manifest, weights, rows)
    if inventory:
        if (manifest.get("client") != client or manifest["build"] != surface["build"]
                or manifest.get("interface") != surface["interface"]):
            raise ValueError(f"{client} event catalog does not match client build {surface['build']}")
        report["catalog"] = _event_report(client, surface, manifest, dict.fromkeys(manifest["events"], 1), rows)
    return report


def _event_report(client, surface, manifest, weights, rows):
    catalog = manifest["events"].copy()
    references = {}
    # The generated lists only show registration. ExpansionTrial consumes an optional fifth field.
    expansion = "UPDATE_EXPANSION_LEVEL"
    if (surface["build"] == manifest["build"]
            and (client, surface["build"]) in {("era", "1.15.9.71313"), ("forever", "1.60.1.71427"), ("forever", "1.60.1.71542"),
                                            ("forever", "1.60.1.71619")}
            and catalog.get(expansion) == {"documented": False}):
        catalog[expansion] = {"required": 4, "payload": 5}
        references[expansion] = "https://warcraft.wiki.gg/wiki/Event:UPDATE_EXPANSION_LEVEL"
    triggers, mismatches, unchecked = {}, set(), set()
    primitive = {"number": "number", "luaIndex": "number", "cstring": "string", "string": "string",
                 "bool": "boolean", "boolean": "boolean", "table": "table",
                 "UnitTokenVariant": "string", "UnitCastBarID": "number", "VoiceChatID": "number",
                 "time_t": "number", "WOWMONEY": "number", "fileID": "number",
                 "ItemLocation": "table", "AzeriteItemLocation": "table", "AzeriteEmpoweredItemLocation": "table",
                 "NamePlateFrame": "table", "ScriptRegion": "table", "GarrisonFollower": "string",
                 "textureKit": "string", "SpellIdentifier": ("number", "string")}
    # Metadata alone does not establish how an enum crosses the Lua boundary.
    # Nameplate callbacks in particular carry unit tokens despite UnitTokenType.
    if manifest["build"] == surface["build"]:
        for alias, declaration in manifest.get("fieldKinds", {}).items():
            if declaration == "Structure":
                primitive[alias] = "table"
            elif declaration == "Enumeration" and alias != "UnitTokenType":
                values = surface.get("enums", {}).get(alias)
                if values and all(type(v) is int for v in values.values()):
                    primitive[alias] = "number"
    wrong_types, unchecked_types, nil_guids = set(), set(), set()
    for line in rows:
        trigger, name, count, *signature = line.split("\t")
        if name not in weights:
            continue
        triggers.setdefault(name, set()).add(trigger)
        spec = catalog.get(name, {})
        if "payload" not in spec:
            unchecked.add(name)
        elif not spec["required"] <= int(count) <= spec["payload"]:
            mismatches.add((name, trigger, int(count)))
        if not signature:  # Earlier probes report counts only.
            if int(count):
                unchecked_types.add(name)
            continue
        actual = signature[0].split(",") if signature[0] else []
        if len(actual) != int(count):
            raise ValueError(f"{name} has inconsistent callback argument counts")
        types = spec.get("types", [])
        for i, received in enumerate(actual, 1):
            expected = types[i - 1] if i <= len(types) else ""
            if received == "secret":
                unchecked_types.add(name)
                continue
            alias = expected.rstrip("?")
            kind = primitive.get(alias)
            if alias == "UnitTokenType" and name.startswith(("NAME_PLATE_UNIT_", "FORBIDDEN_NAME_PLATE_UNIT_")):
                kind = "string"
            if alias == "WOWGUID":
                if received == "nil" and expected == "WOWGUID":
                    # Stock handlers accept absent GUIDs in some circumstances (#875).
                    nil_guids.add((name, trigger, i))
                else:
                    kind = "string"
            if not kind:
                unchecked_types.add(name)
            elif received == "nil" and expected.endswith("?"):
                continue
            elif received not in (kind if isinstance(kind, tuple) else (kind,)):
                wrong_types.add((name, trigger, i, expected, received))
    # A supplied notification proves delivery only. Mixed triggers still have an independent path.
    inbound = {name for name, actions in triggers.items() if all(a.startswith("incoming-") for a in actions)}
    total = sum(weights.values())
    return {"interface": surface["interface"], "build": surface["build"],
            "names": len(weights), "observed": len(triggers),
            "weightedShare": share(sum(weights[name] for name in triggers), total),
            "inboundOnly": sorted(inbound),
            "withoutInboundShare": share(sum(weights[name] for name in triggers.keys() - inbound), total),
            "payloadUnchecked": sorted(unchecked),
            "payloadTypeUnchecked": sorted(unchecked_types),
            "payloadNilGUIDs": [{"event": name, "trigger": trigger, "index": i}
                                for name, trigger, i in sorted(nil_guids)],
            "payloadTypeMismatches": [
                {"event": name, "trigger": trigger, "index": i, "expected": expected, "received": received}
                for name, trigger, i, expected, received in sorted(wrong_types)],
            "payloadReferences": {name: url for name, url in references.items() if name in triggers},
            "payloadMismatches": [
                {"event": name, "trigger": trigger, "received": count,
                 "required": catalog[name]["required"], "maximum": catalog[name]["payload"]}
                for name, trigger, count in sorted(mismatches)],
            "triggers": {name: sorted(actions) for name, actions in triggers.items()},
            "unobserved": sorted(weights.keys() - triggers.keys(), key=lambda name: (-weights[name], name))}


def share(n, total):
    if not total:
        return None
    value = n / total
    return value if 0 < value < 1 and round(value, 4) in (0, 1) else round(value, 4)


def measure(usage, client, classes):
    cats = {}
    unclassified = []
    for cat, rows in usage.items():
        tally = {c: 0 for c in CLASSES}
        total = 0
        for name, row in rows.items():
            weight = row[0]
            if not weight:
                continue
            cls = classes.get((cat, name), ("missing", ""))[0]
            if cls not in CLASSES:  # "error" (a classifier failure) or "unknown": unanswered, never dropped from the weight
                if cls == "error":
                    unclassified.append((cat, name))
                cls = "stub"
            tally[cls] = tally.get(cls, 0) + weight
            total += weight
        cats[cat] = {"weight": total, "classes": tally,
                     "answered": share(sum(tally.get(c, 0) for c in ANSWERED), total)}
    def total(keys):
        head = {c: sum(cats[k]["classes"].get(c, 0) for k in keys if k in cats) for c in CLASSES}
        weight = sum(head.values())
        return {"weight": weight, "classes": head, "answered": share(sum(head[c] for c in ANSWERED), weight)}
    # Calls answered on purpose with nothing (a function whose idle answer is nothing or an empty list): counted as answered, shown
    # apart. The three shares of a total: substantive (modeled + measured), defaulted (a chosen or typed answer, without the
    # nothing ones) and nothing on purpose; with the stub, partial and missing shares they add up to 1.
    def shares(keys, out):
        def is_nothing(cat, name):
            return "(nothing)" in classes.get((cat, name), ("", ""))[1]
        empty = sum(row[0] for cat in keys for name, row in (usage.get(cat) or {}).items() if is_nothing(cat, name))
        w = out["weight"]
        c = out["classes"]
        out["emptyOnPurpose"] = share(empty, w)
        out["substantive"] = share((c["modeled"] + c["measured"]), w)
        out["defaultedOnly"] = share((c["defaulted"] - empty), w)
        return out
    calls = shares(CALLS, total(CALLS))
    headline = shares(HEADLINE, total(HEADLINE))
    return {"headline": headline, "calls": calls, "categories": cats, "unclassified": len(unclassified)}


def target(usage, classes, min_families):
    """The release bar (1.3.0): every name in the headline categories that at least min_families addon families use answers with a
    modeled or measured answer. Returns the share (by name, not weighted) and the names still short of it."""
    names, gaps = 0, []
    for cat in HEADLINE:
        for name, row in (usage.get(cat) or {}).items():
            if row[0] < min_families:
                continue
            names += 1
            cls, src = classes.get((cat, name), ("missing", ""))
            if cls not in ("modeled", "measured"):
                gaps.append((row[0], cat, name, cls, src))
    gaps.sort(key=lambda g: (-g[0], g[1], g[2]))
    return {"minFamilies": min_families, "names": names, "substantive": share(names - len(gaps), names),
            "gaps": [list(g) for g in gaps]}


def uncovered(usage, classes, top):
    rows = []
    for cat in HEADLINE:
        for name, row in (usage.get(cat) or {}).items():
            cls, src = classes.get((cat, name), ("missing", ""))
            if cls not in ANSWERED and row[0]:
                rows.append((row[0], cat, name, cls, src))
    rows.sort(key=lambda r: (-r[0], r[1], r[2]))
    return rows[:top]


def pct(x):
    if x is None:
        return "  -  "
    if 0.9995 <= x < 1:
        return "<100%"
    if 0 < x <= 0.0005:
        return "<0.1%"
    return "%5.1f%%" % (100 * x)


def report(client, families, result, prev, top_rows):
    lines = ["%s: %d addon families" % (client, families)]
    h = result["headline"]
    delta = ""
    if prev and prev.get("headline", {}).get("answered") is not None and h["answered"] is not None:
        delta = "  (%+.1f points since the last run)" % (100 * (h["answered"] - prev["headline"]["answered"]))
    lines.append("  answered, weighted by use: %s%s" % (pct(h["answered"]), delta))
    lines.append("  calls answered (api, cApi, widgetMethods): %s" % pct(result["calls"]["answered"]))
    lines.append("    substantive (modeled + measured): %s   defaulted (without nothing): %s   nothing on purpose: %s"
                 % (pct(result["calls"].get("substantive")), pct(result["calls"].get("defaultedOnly")),
                    pct(result["calls"].get("emptyOnPurpose"))))
    if result.get("unclassified"):
        lines.append("  WARNING: the probe failed on %d names (counted as stubs)" % result["unclassified"])
    lines.append("  %-14s %7s  %s" % ("category", "answered", "  ".join("%9s" % c for c in CLASSES)))
    for cat, c in sorted(result["categories"].items()):
        w = c["weight"] or 1
        lines.append("  %-14s %7s  %s" % (cat + ("" if cat in HEADLINE else "*"), pct(c["answered"]),
                                          "  ".join("%8.1f%%" % (100 * c["classes"].get(k, 0) / w) for k in CLASSES)))
    lines.append("  (* not in the headline)")
    if "events" in result["categories"]:
        lines.append("  The events row counts static lifecycle support only.")
        delivery = result.get("eventDelivery")
        if delivery:
            lines.append("  Simulator events received by the fixture: %d/%d used names (%s weighted by use)."
                         % (delivery["observed"], delivery["names"], pct(delivery["weightedShare"])))
            if "eventGaps" in result.get("inventoryScope", {}):
                gaps = result["inventoryScope"]["eventGaps"]
                lines.append("  Unobserved events: %d active, %d deferred, %d restricted."
                             % (len(gaps["active"]), len(gaps["deferredBy"]), len(gaps["restrictedBy"])))
            if "catalog" in delivery:
                catalog = delivery["catalog"]
                lines.append("  Event catalog including unused names: %d/%d received, %d only through inbound fixtures."
                             % (catalog["observed"], catalog["names"], len(catalog["inboundOnly"])))
            lines.append("  Without inbound message fixtures: %s weighted by use (%d names reached only by inbound fixtures)."
                         % (pct(delivery["withoutInboundShare"]), len(delivery["inboundOnly"])))
            lines.append("  Callback argument counts: %d mismatches, %d names without a documented range."
                         % (len(delivery["payloadMismatches"]), len(delivery["payloadUnchecked"])))
            lines.append("  Callback argument types: %d mismatches, %d names with unchecked fields."
                         % (len(delivery.get("payloadTypeMismatches", [])), len(delivery.get("payloadTypeUnchecked", []))))
            if delivery.get("payloadNilGUIDs"):
                lines.append("  Required GUID fields received as nil: %d to review." % len(delivery["payloadNilGUIDs"]))
            lines.append("  Use eventSequence to check your addon's handlers. This probe does not verify live behavior.")
    lines.append("  top uncovered (uses, category, name, class, source):")
    for uses, cat, name, cls, src in top_rows:
        lines.append("    %3d  %-13s %-45s %-8s %s" % (uses, cat, name, cls, src))
    return "\n".join(lines)


def main(argv=None, *, ui_files=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--client", choices=ct.CLIENT_ALIAS, action="append")
    events = p.add_mutually_exclusive_group()
    events.add_argument("--event-types", metavar="CTProbe.lua", help="compare passive callback types for one --client")
    events.add_argument("--event-session", metavar="CTProbe.lua", help="compare only the latest listening window")
    p.add_argument("--inventory", action="store_true", help="include unused census APIs in CSVs and the full event catalog in JSON")
    p.add_argument("--check-base", metavar="DIR", help="only check for standalone API regressions against DIR")
    p.add_argument("--usage", default=USAGE)
    p.add_argument("--top", type=int, default=25)
    p.add_argument("--out", default=OUT)
    p.add_argument("--min-families", type=int, default=3, help="the release bar counts names at least this many families use")
    args = p.parse_args(argv)
    if args.event_types is not None or args.event_session is not None:
        latest = args.event_session is not None
        option = "--event-session" if latest else "--event-types"
        if len(args.client or []) != 1 or args.check_base or args.inventory:
            p.error(option + " needs exactly one --client and runs separately from inventory and base checks")
        client = args.client[0]
        with open(os.path.join(HERE, "clients", client + ".json"), encoding="utf-8") as f:
            surface = json.load(f)
        try:
            db = ct.sv_json(args.event_session if latest else args.event_types)["CTProbeDB"]
            if latest:
                event_result = compare_event_session(client, db["eventTypeSessions"][surface["build"]], event_rows(surface))
                incomplete = not event_result["samples"] or event_result["dropped"] > 0 or "unavailable" in event_result["listeners"].values()
            else:
                samples = db["eventTypes"][surface["build"]]
                event_result = dict(events=compare_event_types(client, samples, event_rows(surface)))
                incomplete = False
        except (KeyError, TypeError, ValueError, OSError):
            p.error("Missing or invalid CTProbe event types for " + surface["build"])
        print(json.dumps(dict(client=client, build=surface["build"], **event_result), sort_keys=True))
        return int(incomplete or any(s != "matched" for group in event_result["events"].values() for s in group.values()))
    clients = args.client or ct.CLIENT_ALIAS
    if args.check_base is not None:
        def compare(client):
            before = standalone_inventory(client, args.check_base)
            after = standalone_inventory(client, ROOT)
            return before, after

        failed = False
        for client, (before, after) in ct.by_client(clients, compare).items():
            losses = inventory_losses(before, after)
            print(f"{client}: {len(after)} APIs, {len(losses)} regressions, {dict(Counter(after.values()))}")
            for category, name in losses:
                key = category, name
                print(f"  {category} {name}: {before.get(key, 'new')} -> {after.get(key, 'removed')}")
            failed |= bool(losses)
        return int(failed)
    load_env()
    with open(args.usage, encoding="utf-8") as f:
        doc = json.load(f)
    os.makedirs(args.out, exist_ok=True)
    captures = {}
    if args.inventory:
        with open(os.path.join(HERE, "clients", "measured-values.json"), encoding="utf-8") as f:
            measured = json.load(f)["clients"]

    def scan(client):
        lines = []
        files = {} if ui_files is not None else None
        # Static interaction hints have no delivery or fidelity weight.
        scanned = doc["usage"].get(client) or {}
        usage = {k: v for k, v in scanned.items() if k not in ("tableCalls", "hookCandidates")}
        names = [(cat, name) for cat, rows in usage.items() for name in rows]
        if args.inventory:
            with open(os.path.join(HERE, "clients", client + ".json"), encoding="utf-8") as f:
                surface = json.load(f)
            inventory = inventory_names(surface)
            all_classes = probe(client, names + sorted(inventory.difference(names)), ui_files=files)
            with open(os.path.join(ROOT, "tests", "fixtures", "CTProbe", client + "-inventory.json"), encoding="utf-8") as f:
                capture = json.load(f)
            deferred = deferred_features(surface["build"], inventory, capture)
            scope = {"active": {}, "deferred": {}, "byGate": Counter(deferred.values()), "modelScope": {}}
            totals = write_inventory(os.path.join(args.out, client + "-inventory.csv"), surface, inventory,
                                     all_classes, scanned, deferred, scope["modelScope"])
            lines.append(f"{client} reviewed active models: {dict(scope['modelScope']['active'])}")
            path = os.environ.get("CT_UI_SOURCE_" + client.upper())
            empty = {key for key in inventory if key not in deferred
                     and all_classes.get(key) == ("defaulted", "blizzard-ui (nothing)")}
            verified = verified_loads(client, path, empty) if path else {}
            scope["verifiedAfterLoad"] = {name: result for (_, name), result in verified.items()}
            scope["activeGaps"] = active_gaps(inventory, all_classes, deferred, verified)
            scope["gapWork"] = gap_work(scope["activeGaps"])
            counts_by_kind = {k: sum(v.values()) for k, v in sorted(scope["activeGaps"].items())}
            lines.append(f"{client} active gaps: {counts_by_kind}")
            lines.append(f"{client} gap work: {scope['gapWork']}")
            for group, counts in totals.items():
                off = Counter(all_classes[key][0] for key in deferred if (key[0] in CALLS) == (group == "calls"))
                scope["deferred"][group] = off
                scope["active"][group] = counts - off
                lines.append(f"{client} active {group} ({sum(counts.values()) - sum(off.values())}), deferred {sum(off.values())}: {dict(counts - off)}")
                lines.append("%s inventory %s (%d): %s" % (client, group, sum(counts.values()), dict(counts)))
            classes = {key: all_classes[key] for key in names}
        else:
            classes = probe(client, names)
        result = measure(usage, client, classes)
        if args.inventory:
            result["inventoryScope"] = scope
        if args.inventory or usage.get("events"):
            result["eventDelivery"] = event_delivery(client, usage.get("events", {}), inventory=args.inventory)
            if args.inventory:
                delivery = result["eventDelivery"]
                for key, observations in (("eventGaps", delivery), ("catalogEventGaps", delivery["catalog"])):
                    scope[key] = event_gaps(surface["build"], observations["unobserved"], capture, measured[client]["functions"])
        result["target"] = target(usage, classes, args.min_families)
        result["items"] = {"%s\t%s" % k: v[0] for k, v in sorted(classes.items())}
        path = os.path.join(args.out, client + ".json")
        prev = None
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                prev = json.load(f)
            os.replace(path, os.path.join(args.out, client + ".previous.json"))
        with open(path, "w", encoding="utf-8") as f:
            json.dump(result, f, indent=1, sort_keys=True)
        t = result["target"]
        lines.append("%s: release bar: %s of %d names used by %d or more families answer modeled or measured (%d short)"
                     % (client, pct(t["substantive"]), t["names"], t["minFamilies"], len(t["gaps"])))
        lines.append(report(client, doc["families"].get(client, 0), result, prev, uncovered(usage, classes, args.top)))
        if prev:
            changed = [(k, prev["items"].get(k), v) for k, v in result["items"].items() if prev.get("items", {}).get(k) != v]
            if changed:
                lines.append("  changed since the last run:")
                for k, old, new in changed[:50]:
                    lines.append("    %-60s %s -> %s" % (k.replace("\t", " "), old, new))
        return lines, files, (surface["build"], capture) if args.inventory else None

    for client, (lines, files, evidence) in ct.by_client(clients, scan).items():
        for line in lines:
            print(line)
        print()
        if evidence:
            captures[client] = evidence
            if ui_files is not None:
                ui_files[client] = files
    if captures:
        write_revision_evidence(args.out, captures)
    return 0


if __name__ == "__main__":
    sys.exit(main())
