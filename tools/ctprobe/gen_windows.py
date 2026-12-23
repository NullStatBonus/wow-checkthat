"""Writes CTProbeWindows/Windows_<Client>.lua: the fixed window and frame path lists the probe reads.

Paths come from tools/clients/frame-layout.json: the top frame, its parentKey children (breadth first), then the named frames listed in
`also`. A window never has more than LIMIT paths.

The login list (every census frame that its XML hides) needs the UI sources, given as era=<dir> forever=<dir> or in
CT_UI_SOURCE_ERA and CT_UI_SOURCE_FOREVER. Without them the list already in the file stays, and --check skips it.

    python3 tools/ctprobe/gen_windows.py [era=<dir> forever=<dir>] [--check]
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tools/ctprobe/CTProbeWindows"
LIMIT = 150
SUFFIX = {"era": "Vanilla", "forever": "Camelot"}


# `tab`: the frame that must also be visible, for a window that several rows share.
def win(wid, label, key, tops, also=(), extra=False, tab=None):
    return {"tab": tab, "id": wid, "label": label, "key": key, "tops": tops, "also": also, "extra": extra}


# `also` holds regular expressions for global names in the layout file that belong to the window but are not parentKey children.
EXTRA = [
    win("merchant", "Merchant", "right-click a vendor", ["MerchantFrame"], ["MerchantFrame.+", "MerchantItem\\d+"], True),
    win("mail", "Mailbox", "right-click a mailbox", ["MailFrame"], ["MailFrame.+", "InboxFrame", "SendMailFrame"], True),
    win("bank", "Bank", "right-click a banker", ["BankFrame"], ["BankFrame.+"], True),
    win("trainer", "Trainer", "talk to a trainer", ["ClassTrainerFrame"], ["ClassTrainerFrame.+"], True),
    win("gossip", "NPC talk window", "talk to a townsperson", ["GossipFrame"], ["GossipFrame.+"], True),
]
WINDOWS = {
    "era": [
        win("character", "Character", "C", ["CharacterFrame"], ["CharacterFrame.+", "PaperDollFrame", "Character\\w+Slot", "CharacterModelFrame", "CharacterAttributesFrame", "CharacterNameFrame"], tab="PaperDollFrame"),
        win("reputation", "Reputation tab", "U", ["ReputationFrame"], ["Reputation.+"]),
        win("skills", "Skills tab", "K", ["SkillFrame"], ["SkillFrame.+", "SkillRankFrame\\d+", "SkillListScrollFrame", "SkillDetailScrollFrame"]),
        win("honor", "Honor tab", "H", ["HonorFrame"], ["HonorFrame.+"]),
        win("spellbook", "Spellbook", "P", ["SpellBookFrame"], ["SpellBook.+", "SpellButton\\d+"]),
        win("talents", "Talents (level 10 and up)", "N", ["PlayerTalentFrame", "TalentFrame"], ["PlayerTalentFrame.+", "TalentFrame.+"]),
        win("questlog", "Quest log", "L", ["QuestLogFrame"], ["QuestLog.+", "EmptyQuestLogFrame"]),
        win("worldmap", "World map", "M", ["WorldMapFrame"], ["WorldMapFrame.+"]),
        win("friends", "Friends", "O", ["FriendsFrame"], ["FriendsFrame.+", "FriendsListFrame"]),
        win("guild", "Guild tab (if you are in a guild)", "J", ["GuildFrame"], ["GuildFrame.+", "GuildListScrollFrame"]),
        win("bags", "Bags", "B", ["ContainerFrame1"], ["ContainerFrame1\\D.*", "ContainerFrame[2-5]"]),
        win("macros", "Macros", "type /macro", ["MacroFrame"], ["MacroFrame.+", "MacroButton\\d+"]),
        win("gamemenu", "Game menu", "Esc", ["GameMenuFrame"], ["GameMenuButton.+"]),
        win("settings", "Options", "Esc, then Options", ["SettingsPanel"], []),
        win("help", "Help", "Esc, then Support", ["HelpFrame"], []),
    ] + EXTRA,
    "forever": [
        win("character", "Character", "C", ["CharacterFrame"], ["CharacterFrame.+", "PaperDollFrame", "Character\\w+Slot"], tab="PaperDollFrame"),
        win("reputation", "Reputation tab", "U, or the tab in Character", ["ReputationFrame"], ["Reputation.+"]),
        win("skills", "Skills tab", "K, or the tab in Character", ["SkillsFrame"], ["SkillsFrame.+"]),
        win("spells", "Spellbook and talents", "P or N", ["PlayerSpellsFrame"], ["PlayerSpellsFrame.+"]),
        win("professions", "Professions book", "its menu button", ["ProfessionsFrame"], ["ProfessionsBook.+"]),
        win("questlog", "Quest log", "L", ["QuestMapFrame"], ["QuestMapFrame.+", "QuestMapDetailsScrollFrame"]),
        win("worldmap", "World map", "M", ["WorldMapFrame"], ["WorldMapFrame.+"]),
        win("friends", "Friends", "O", ["SocialUIFrame", "FriendsFrame"], ["FriendsFrame.+", "SocialUI.+"]),
        win("guild", "Guild (if you are in a guild)", "J", ["CommunitiesFrame", "GuildFrame"], ["CommunitiesFrame.+"]),
        win("bags", "Bags", "B", ["ContainerFrame1", "ContainerFrameCombinedBags"], ["ContainerFrame1\\D.*", "ContainerFrame[2-5]"]),
        win("macros", "Macros", "type /macro", ["MacroFrame"], ["MacroFrame.+"]),
        win("gamemenu", "Game menu", "Esc", ["GameMenuFrame"], []),
        win("settings", "Options", "Esc, then Options", ["SettingsPanel"], []),
        win("help", "Help", "Esc, then Support", ["HelpFrame"], []),
        win("calendar", "Calendar", "click the clock or date by the minimap", ["CalendarFrame"], ["CalendarFrame.+"]),
    ] + EXTRA,
}

IDENT = re.compile(r"^[A-Za-z_]\w*$")


def paths(window, layout):
    """Top frames, their parentKey trees breadth first, then the matching named frames and their trees."""
    named = [n for pattern in window["also"] for n in sorted(layout) if re.fullmatch(pattern, n)]
    found, seen = [], set()

    def add(path):
        if path not in seen and len(found) < LIMIT:
            seen.add(path)
            found.append(path)

    def tree(roots):
        level = [(r, layout.get(r, {})) for r in roots]
        while level:
            below = []
            for path, node in level:
                add(path)
                below += [(path + "." + k, v) for k, v in sorted(node.get("c", {}).items()) if IDENT.match(k)]
            level = below

    for top in window["tops"]:
        add(top)
    # Named frames come before the deep parts of a large tree (the guild window has hundreds).
    for top in window["tops"]:
        for k in sorted(layout.get(top, {}).get("c", {})):
            if IDENT.match(k):
                add(top + "." + k)
    for name in named:
        if IDENT.match(name):
            add(name)
    tree(window["tops"] + named)
    return found


def hidden_names(client, source):
    """The census frames that the UI source hides, from tools/frame_fields_from_source.lua --hidden."""
    result = subprocess.run(["luajit", "tools/frame_fields_from_source.lua", "--hidden", "%s=%s" % (client, source)],
                            cwd=ROOT, capture_output=True, text=True, check=True, timeout=300)
    names = [line.split(" ", 1)[1] for line in result.stdout.splitlines() if line.startswith(client + " ")]
    if not names:
        raise ValueError("%s: the UI source gave no hidden frames" % client)
    return names


def saved_names(text):
    """The login list already in a generated file."""
    match = re.search(r"^ns\.login = \{\n(.*?)^\}$", text, re.M | re.S)
    return [json.loads(line.strip().rstrip(",")) for line in match.group(1).splitlines()] if match else []


def render(client, layout, login):
    q = json.dumps
    out = ["-- Written by tools/ctprobe/gen_windows.py from tools/clients/frame-layout.json. Do not edit.",
           "local _, ns = ...", "ns.client = %s" % q(client), "ns.windows = {"]
    for w in WINDOWS[client]:
        out.append("    { id = %s, label = %s, key = %s, extra = %s,%s\n        tops = { %s },\n        paths = {" % (
            q(w["id"]), q(w["label"]), q(w["key"]), "true" if w["extra"] else "false", " tab = %s," % q(w["tab"]) if w["tab"] else "", ", ".join(map(q, w["tops"]))))
        out += ["            %s," % q(p) for p in paths(w, layout)]
        out.append("        } },")
    out += ["}", "-- Census frames that their XML hides: the probe reads IsShown of each once after login.", "ns.login = {"]
    out += ["    %s," % q(n) for n in login]
    return "\n".join(out + ["}", ""])


def main(argv):
    data = json.loads((ROOT / "tools/clients/frame-layout.json").read_text(encoding="utf-8"))["clients"]
    sources = dict(a.split("=", 1) for a in argv if "=" in a)
    stale = []
    for client, suffix in SUFFIX.items():
        target = OUT / ("Windows_%s.lua" % suffix)
        old = target.read_text(encoding="utf-8") if target.exists() else ""
        source = sources.get(client) or os.environ.get("CT_UI_SOURCE_" + client.upper())
        if source:
            login = hidden_names(client, Path(source).resolve())
        else:
            login = saved_names(old)
            print("%s: no UI source, the login list is %s" % (client, "not checked" if "--check" in argv else "kept"))
        text = render(client, data[client], login)
        if "--check" in argv:
            if old != text:
                stale.append(target.name)
        else:
            target.write_text(text, encoding="utf-8")
        print(client, len(WINDOWS[client]), "windows", sum(len(paths(w, data[client])) for w in WINDOWS[client]), "paths",
              len(login), "login frames")
    if stale:
        print("stale:", ", ".join(stale))
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
