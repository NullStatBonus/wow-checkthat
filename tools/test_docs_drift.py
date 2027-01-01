"""Code -> Docs drift guardrails: keep CLI commands/flags, harness APIs, schemas, cookbook recipes, library pins, and doc hygiene in sync."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

import ct
import test_ct

ROOT = Path(__file__).resolve().parents[1]


def read_text(rel_path):
    return (ROOT / rel_path).read_text(encoding="utf-8")


def stable_command_flags(ct_source):
    """Map each command in ct.STABLE_COMMANDS to its declared --long flags."""
    stable = set(ct.STABLE_COMMANDS)
    out = {}
    for part in ct_source.split("sub.add_parser(")[1:]:
        match = re.match(r'"([\w-]+)"', part)
        if not match:
            continue
        name = match.group(1)
        if name in stable:
            out[name] = sorted(set(re.findall(r'add_argument\("(--[\w-]+)"', part)))
    return out


def missing_stable_commands_in_table(commands, table_text):
    return [cmd for cmd in commands if not re.search(rf"\bct {re.escape(cmd)}\b", table_text)]


def missing_flags_in_docs(flags_by_cmd, docs_blob):
    missing = {}
    for cmd, flags in sorted(flags_by_cmd.items()):
        absent = [flag for flag in flags if flag not in docs_blob]
        if absent:
            missing[cmd] = absent
    return missing


def extract_addon_test_options(lua_source):
    match = re.search(r"local OPTIONS = \{(.*?)\}", lua_source, re.S)
    if not match:
        raise ValueError("OPTIONS table not found in tools/addon_test.lua")
    return sorted(set(re.findall(r"([A-Za-z_][A-Za-z0-9_]*)\s*=\s*true", match.group(1))))


def extract_ctx_keys(entry_runner_source):
    start = entry_runner_source.index("        ctx = {\n")
    end = entry_runner_source.index("        return ctx\n", start)
    block = entry_runner_source[start:end]
    keys = set(re.findall(r"^            ([A-Za-z_][A-Za-z0-9_]*)\s*=", block, re.M))
    keys.update(re.findall(r"\bctx\.([A-Za-z_][A-Za-z0-9_]*)\s*=", block))
    return sorted(keys)


def extract_character_areas(fake_character_source):
    match = re.search(r"local AREAS = \{(.*?)\}", fake_character_source, re.S)
    if not match:
        raise ValueError("AREAS table not found in tests/fake_character.lua")
    return sorted(set(re.findall(r'"([A-Za-z_][A-Za-z0-9_]*)"', match.group(1))))


def extract_capi_state_areas(root=ROOT):
    """Collect every ctx.state area registered across tests/fake_*.lua."""
    areas = set()
    fake_capi = (root / "tests" / "fake_capi.lua").read_text(encoding="utf-8")
    m_areas = re.search(r"local AREAS = \{(.*?)\}", fake_capi, re.S)
    if not m_areas:
        raise ValueError("AREAS table not found in tests/fake_capi.lua")
    areas.update(re.findall(r'"([A-Za-z_][A-Za-z0-9_]*)"', m_areas.group(1)))

    for path in sorted((root / "tests").glob("fake_*.lua")):
        text = path.read_text(encoding="utf-8")
        areas.update(re.findall(r"(?:capi|api)\.areas\.([A-Za-z_][A-Za-z0-9_]*)\s*=", text))
        if path.name == "fake_capi_state.lua":
            areas.update(re.findall(r'\barea\("([A-Za-z_][A-Za-z0-9_]*)"', text))
            areas.update(re.findall(r'\bsetup\("([A-Za-z_][A-Za-z0-9_]*)"', text))
            for block in re.findall(r"for areaName, event in pairs\(\{(.*?)\}\)", text, re.S):
                areas.update(re.findall(r"([A-Za-z_][A-Za-z0-9_]*)\s*=", block))
        elif path.name == "fake_final.lua":
            areas.update(re.findall(r'\bbooleanMap\("([A-Za-z_][A-Za-z0-9_]*)"', text))
    return sorted(areas)


def collect_schema_property_keys(node, out=None):
    if out is None:
        out = set()
    if isinstance(node, dict):
        props = node.get("properties")
        if isinstance(props, dict):
            out.update(props.keys())
        for value in node.values():
            collect_schema_property_keys(value, out)
    elif isinstance(node, list):
        for item in node:
            collect_schema_property_keys(item, out)
    return sorted(out)


def extract_lua_blocks(markdown_text):
    return re.findall(r"```lua\r?\n(.*?)```", markdown_text, re.S)


def _split_top_level_args(arg_text):
    """Split a Lua call's argument text on top-level commas, ignoring strings, comments, and nested brackets."""
    args, buf = [], []
    depth, quote, escaped = 0, None, False
    i, n = 0, len(arg_text)
    while i < n:
        ch = arg_text[i]
        if quote:
            buf.append(ch)
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == quote:
                quote = None
            i += 1
            continue
        if ch == "-" and i + 1 < n and arg_text[i + 1] == "-":
            nl = arg_text.find("\n", i)
            i = n if nl < 0 else nl + 1
            continue
        if ch in ('"', "'"):
            quote = ch
            buf.append(ch)
        elif ch in "([{":
            depth += 1
            buf.append(ch)
        elif ch in ")]}":
            depth -= 1
            buf.append(ch)
        elif ch == "," and depth == 0:
            args.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
        i += 1
    tail = "".join(buf).strip()
    if tail:
        args.append(tail)
    return args


def extract_ctx_fire_calls(lua_code):
    """Return [(event_name, arg_count)] for literal ctx.fire("EVENT", ...) calls in lua_code."""
    calls = []
    for match in re.finditer(r"\bctx\.fire\s*\(", lua_code):
        i = match.end()
        depth, quote, escaped = 1, None, False
        n = len(lua_code)
        while i < n and depth > 0:
            ch = lua_code[i]
            if quote:
                if escaped:
                    escaped = False
                elif ch == "\\":
                    escaped = True
                elif ch == quote:
                    quote = None
            elif ch == "-" and i + 1 < n and lua_code[i + 1] == "-":
                nl = lua_code.find("\n", i)
                i = n if nl < 0 else nl
            elif ch in ('"', "'"):
                quote = ch
            elif ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            i += 1
        if depth != 0:
            continue
        inner = lua_code[match.end():i - 1]
        parts = _split_top_level_args(inner)
        if not parts:
            continue
        ev_match = re.fullmatch(r"""["']([A-Z0-9_]+)["']""", parts[0])
        if ev_match:
            calls.append((ev_match.group(1), len(parts) - 1))
    return calls


def check_event_arities(calls, client_events):
    """Verify each (event_name, arg_count) against tools/events/{era,forever}.json."""
    problems = []
    for event_name, argc in calls:
        matching_clients = [cl for cl, evs in client_events.items() if event_name in evs]
        if not matching_clients:
            problems.append(f"unknown event {event_name!r}")
            continue
        # At level 9+, ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", ...) feeds CombatLogGetCurrentEventInfo().
        if event_name == "COMBAT_LOG_EVENT_UNFILTERED":
            continue
        ok_clients = []
        for cl in matching_clients:
            spec = client_events[cl][event_name]
            req = spec.get("required", 0)
            max_args = spec.get("payload", req)
            if req <= argc <= max_args:
                ok_clients.append(cl)
        if not ok_clients:
            details = ", ".join(
                f"{cl}: {client_events[cl][event_name].get('required', 0)}..{client_events[cl][event_name].get('payload', 0)}"
                for cl in matching_clients
            )
            problems.append(f"{event_name} passed {argc} arg(s), expected ({details})")
    return problems


def find_header_problems(doc_paths, *, allow_custom_header=()):
    """Verify shared H1 (# CheckThat — ...), banner image, and top nav bar."""
    allow = set(allow_custom_header)
    problems = []
    for rel in sorted(doc_paths):
        if rel in allow:
            continue
        text = read_text(rel)
        first_line = text.splitlines()[0].strip() if text else ""
        if not first_line.startswith("# CheckThat — "):
            problems.append(f"{rel}: H1 must start with '# CheckThat — ' (got {first_line!r})")
        if "images/banner.png" not in text:
            problems.append(f"{rel}: missing banner image (images/banner.png)")
        if "**[Overview](../README.md)**" not in text:
            problems.append(f"{rel}: missing top nav bar (**[Overview](../README.md)**)")
    return problems


def find_orphan_docs(doc_paths, source_paths, *, exempt=()):
    """Return docs under docs/*.md with zero incoming relative links from other repo markdown files."""
    exempt_set = set(exempt)
    incoming = {rel: set() for rel in doc_paths}
    for src_rel in source_paths:
        src_path = ROOT / src_rel
        if not src_path.is_file():
            continue
        text = src_path.read_text(encoding="utf-8")
        src_dir = os.path.dirname(src_rel)
        for link in re.findall(r"\]\(([^)#\s]+)", text):
            if re.match(r"([a-z][a-z0-9+.-]*:|//)", link, re.I):
                continue
            dest = os.path.normpath(os.path.join(src_dir, link)).replace("\\", "/")
            if dest in incoming and dest != src_rel:
                incoming[dest].add(src_rel)
    return sorted(rel for rel, srcs in incoming.items() if not srcs and rel not in exempt_set)


class CliDocsDrift(unittest.TestCase):
    def test_every_stable_command_appears_in_tools_guide_decision_table(self):
        guide = read_text("docs/tools-guide.md")
        table = guide.split("## Decision table", 1)[1].split("## Glossary", 1)[0]
        missing = missing_stable_commands_in_table(ct.STABLE_COMMANDS, table)
        self.assertEqual(missing, [], "Stable commands missing from docs/tools-guide.md Decision table")

    def test_every_stable_command_flag_is_documented(self):
        flags = stable_command_flags(read_text("tools/ct.py"))
        self.assertEqual(set(flags), set(ct.STABLE_COMMANDS))
        docs_blob = "\n".join(read_text(path) for path in test_ct.CT_DOCS)
        missing = missing_flags_in_docs(flags, docs_blob)
        self.assertEqual(missing, {}, "Stable CLI flags undocumented across CT_DOCS")

    def test_cli_helpers_catch_undocumented_command_and_flag(self):
        self.assertEqual(missing_stable_commands_in_table(["test", "bogus"], "| `ct test` |"), ["bogus"])
        self.assertEqual(missing_flags_in_docs({"test": ["--strict", "--missing-flag"]}, "use --strict"), {"test": ["--missing-flag"]})


class HarnessApiDocsDrift(unittest.TestCase):
    def test_every_ct_test_option_is_documented(self):
        options = extract_addon_test_options(read_text("tools/addon_test.lua"))
        self.assertGreaterEqual(len(options), 18)
        doc = read_text("docs/addon-tests.md")
        missing = [opt for opt in options if opt not in doc]
        self.assertEqual(missing, [], "ct.test OPTIONS keys missing from docs/addon-tests.md")

    def test_every_ctx_member_is_documented(self):
        keys = extract_ctx_keys(read_text("tools/entry_runner.lua"))
        self.assertGreaterEqual(len(keys), 40)
        docs = "\n".join(read_text(p) for p in ("docs/addon-tests.md", "docs/offline-levels.md", "docs/visual-setup.md"))
        missing = [key for key in keys if key not in docs]
        self.assertEqual(missing, [], "ctx.* keys missing from addon-tests / offline-levels / visual-setup docs")

    def test_every_character_fixture_area_is_documented(self):
        areas = extract_character_areas(read_text("tests/fake_character.lua"))
        self.assertGreaterEqual(len(areas), 80)
        doc = read_text("docs/fixtures.md")
        missing = [area for area in areas if area not in doc]
        self.assertEqual(missing, [], "ctx.character AREAS missing from docs/fixtures.md")

    def test_every_capi_state_fixture_area_is_documented(self):
        areas = extract_capi_state_areas()
        self.assertGreaterEqual(len(areas), 100)
        doc = read_text("docs/fixtures.md")
        missing = [area for area in areas if area not in doc]
        self.assertEqual(missing, [], "ctx.state areas missing from docs/fixtures.md")

    def test_harness_extractors_catch_missing_entries(self):
        opts = extract_addon_test_options("local OPTIONS = { mocks = true, brandNewOpt = true }\n")
        self.assertIn("brandNewOpt", opts)
        self.assertEqual([o for o in opts if o not in "mocks"], ["brandNewOpt"])


class SchemaDocsDrift(unittest.TestCase):
    def test_every_plan_v1_and_v2_schema_key_is_documented(self):
        docs = read_text("docs/authoring-plans.md") + "\n" + read_text("docs/offline-and-recordings.md")
        for schema_path in ("schema/test-plan.schema.json", "schema/test-plan-v2.schema.json"):
            keys = collect_schema_property_keys(json.loads(read_text(schema_path)))
            self.assertGreater(len(keys), 100)
            missing = [k for k in keys if k not in docs]
            self.assertEqual(missing, [], f"{schema_path} keys missing from plan docs")

    def test_every_run_results_schema_key_is_documented(self):
        doc = read_text("docs/results-format.md")
        keys = collect_schema_property_keys(json.loads(read_text("schema/run-results.schema.json")))
        self.assertGreater(len(keys), 60)
        missing = [k for k in keys if k not in doc]
        self.assertEqual(missing, [], "schema/run-results.schema.json keys missing from docs/results-format.md")

    def test_schema_key_collector_catches_nested_undocumented_key(self):
        sample = {"properties": {"outer": {"properties": {"undocumentedNestedKey": {"type": "string"}}}}}
        keys = collect_schema_property_keys(sample)
        self.assertEqual(keys, ["outer", "undocumentedNestedKey"])


class CookbookRecipesDrift(unittest.TestCase):
    def test_every_recipe_lua_block_is_valid_lua51(self):
        if not shutil.which("luajit"):
            self.skipTest("luajit is not installed")
        blocks = extract_lua_blocks(read_text("docs/recipes.md"))
        self.assertGreaterEqual(len(blocks), 14, "Expected at least 14 Lua blocks in docs/recipes.md")
        with tempfile.TemporaryDirectory() as tmp:
            paths = []
            for idx, code in enumerate(blocks, 1):
                path = os.path.join(tmp, f"recipe_{idx}.lua")
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write(code)
                paths.append(path)
                compiled = subprocess.run(["luajit", "-bl", path], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
                self.assertEqual(compiled.returncode, 0, f"docs/recipes.md Lua block #{idx} failed luajit compile:\n{compiled.stderr}")
            # Also scan with CheckThat's Lua 5.1 syntax validator.
            scan = subprocess.run(["luajit", str(ROOT / "tools" / "lua51_check.lua"), *paths], capture_output=True, text=True)
            self.assertEqual(scan.returncode, 0, f"docs/recipes.md Lua 5.1 check failed:\n{scan.stdout}{scan.stderr}")

    def test_every_recipe_ctx_fire_matches_client_event_arity(self):
        client_events = {
            cl: json.loads(read_text(f"tools/events/{cl}.json"))["events"]
            for cl in ("era", "forever")
        }
        calls = []
        for block in extract_lua_blocks(read_text("docs/recipes.md")):
            calls.extend(extract_ctx_fire_calls(block))
        self.assertGreaterEqual(len(calls), 3, "Expected ctx.fire examples in docs/recipes.md")
        problems = check_event_arities(calls, client_events)
        self.assertEqual(problems, [], "docs/recipes.md ctx.fire event arity mismatch")

    def test_event_arity_helper_catches_bad_arity_and_unknown_event(self):
        events = {"era": {"BAG_UPDATE": {"required": 1, "payload": 1}}, "forever": {"BAG_UPDATE": {"required": 1, "payload": 1}}}
        bad = extract_ctx_fire_calls('ctx.fire("BAG_UPDATE")\nctx.fire("NO_SUCH_EVENT", 1)\n')
        problems = check_event_arities(bad, events)
        self.assertEqual(len(problems), 2)
        self.assertIn("BAG_UPDATE", problems[0])
        self.assertIn("NO_SUCH_EVENT", problems[1])


class ThirdPartyVersionsDrift(unittest.TestCase):
    def test_third_party_md_matches_shipped_library_pins(self):
        third_party = read_text("THIRD_PARTY.md")
        versions_lua = read_text("CheckThat/Libs/LibThatThat-1.0/Versions.lua")
        pins = re.findall(r'major="([^"]+)",\s*minor=(\d+)(?:[^}]*revision="([0-9a-f]{40})")?', versions_lua)
        self.assertGreaterEqual(len(pins), 8)
        for major, minor, rev in pins:
            if major == "LibThatThat-1.0":
                self.assertIn(f"(minor {minor})", third_party, f"THIRD_PARTY.md missing LibThatThat minor {minor}")
            elif major == "LibDeflate":
                self.assertIn(f"LibDeflate", third_party)
                self.assertIn(f"(minor {minor})", third_party, f"THIRD_PARTY.md missing LibDeflate minor {minor}")
            else:
                self.assertIn(f"`{major}` (minor {minor})", third_party, f"THIRD_PARTY.md missing {major} minor {minor}")
            if rev:
                self.assertIn(rev, third_party, f"THIRD_PARTY.md missing pinned commit {rev} for {major}")

        libstub = read_text("CheckThat/Libs/LibStub/LibStub.lua")
        stub_minor = re.search(r'LIBSTUB_MINOR\s*=\s*"LibStub",\s*(\d+)', libstub)
        self.assertIsNotNone(stub_minor)
        self.assertIn(f"`LibStub` (minor {stub_minor.group(1)})", third_party)

        libdeflate = read_text("CheckThat/Libs/LibDeflate/LibDeflate.lua")
        deflate_minor = re.search(r"_MINOR\s*=\s*(\d+)", libdeflate)
        self.assertIsNotNone(deflate_minor)
        self.assertIn(f"(minor {deflate_minor.group(1)})", third_party)


class DocHygieneDrift(unittest.TestCase):
    def _doc_paths(self):
        return sorted(f"docs/{p.name}" for p in (ROOT / "docs").glob("*.md"))

    def test_every_doc_page_has_shared_header_banner_and_nav(self):
        problems = find_header_problems(self._doc_paths(), allow_custom_header=("docs/listing.md",))
        self.assertEqual(problems, [], "Doc pages violating shared CheckThat header/banner/nav style")

    def test_every_doc_page_has_at_least_one_incoming_link(self):
        doc_paths = self._doc_paths()
        sources = (
            ["README.md", "CONTRIBUTING.md", "examples/README.md"]
            + doc_paths
            + sorted(f"docs/contracts/{p.name}" for p in (ROOT / "docs" / "contracts").glob("*.md"))
            + sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "skills").glob("*/*.md"))
            + sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "examples").glob("*/README.md"))
        )
        orphans = find_orphan_docs(doc_paths, sources, exempt=("docs/listing.md", "docs/fixture-notes.md"))
        self.assertEqual(orphans, [], "Orphan docs/*.md files with no incoming links")

    def test_hygiene_helpers_catch_orphan_and_missing_header(self):
        self.assertEqual(find_orphan_docs(["docs/a.md", "docs/orphan.md"], ["README.md"]), ["docs/a.md", "docs/orphan.md"] if "docs/a.md" not in read_text("README.md") else ["docs/orphan.md"])
        self.assertTrue(any("H1" in p for p in find_header_problems(["docs/listing.md"])))


if __name__ == "__main__":
    unittest.main()
