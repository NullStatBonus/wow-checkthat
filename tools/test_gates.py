"""Tests for tools/gates.py: the gate facts on temporary git repositories, the stamp and the hook."""
import atexit, io, json, shlex, os, shutil, subprocess, sys, tempfile, time, unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import gates  # noqa: E402

TOC = "## Interface: 11508\n## Title: CheckThat\n## Version: %s\n"
CHANGELOG = "# Changelog\n\n## 1.3.0\n\n- New: **A thing.** It works.\n"
SCHEMA = {"type": "object", "required": ["steps"], "properties": {"steps": {"type": "array"}, "runId": {"type": "string"}}}


def selected_git_path():
    """Resolve Apple's launcher once. Use the actual path so Git can find its helpers and templates."""
    if sys.platform == "darwin" and shutil.which("git") == "/usr/bin/git":
        try:
            git = subprocess.check_output(["/usr/bin/xcrun", "--find", "git"], text=True,
                                          stderr=subprocess.DEVNULL, timeout=5).strip()
            if os.path.isabs(git) and os.access(git, os.X_OK):
                return git
        except (OSError, subprocess.SubprocessError):
            pass
    return "git"


_git_patch = None


def setUpModule():
    global _git_patch
    git = selected_git_path()
    if git == "git":
        return
    run = subprocess.run

    def run_selected(args, *a, **kw):
        if isinstance(args, list) and args[:1] == ["git"] and not kw.get("shell"):
            args = [git] + args[1:]
        return run(args, *a, **kw)

    _git_patch = mock.patch.object(subprocess, "run", run_selected)
    _git_patch.start()


def tearDownModule():
    # Python 3.9 can skip module cleanups when tearDownModule is absent.
    global _git_patch
    if _git_patch is not None:
        _git_patch.stop()
        _git_patch = None


class GitSelection(unittest.TestCase):
    def test_custom_git_and_other_platforms_keep_their_path(self):
        for platform, git in (("darwin", "/opt/bin/git"), ("linux", "/usr/bin/git")):
            with mock.patch.object(sys, "platform", platform), mock.patch.object(shutil, "which", return_value=git), \
                    mock.patch.object(subprocess, "check_output") as resolve:
                self.assertEqual(selected_git_path(), "git")
                resolve.assert_not_called()

    def test_mac_launcher_uses_the_selected_executable(self):
        with mock.patch.object(sys, "platform", "darwin"), mock.patch.object(shutil, "which", return_value="/usr/bin/git"):
            with mock.patch.object(subprocess, "check_output", side_effect=OSError):
                self.assertEqual(selected_git_path(), "git")
            with mock.patch.object(subprocess, "check_output", return_value=sys.executable + "\n"):
                self.assertEqual(selected_git_path(), sys.executable)


_TEMPLATE = None


def _template_repo():
    """One initialized git repository per worker process; Repo copies it instead of running git init/commit per test."""
    global _TEMPLATE
    if _TEMPLATE is None:
        d = tempfile.mkdtemp()
        atexit.register(shutil.rmtree, d, True)
        def g(*args):
            return subprocess.run(["git", "-C", d] + list(args), check=True, stdout=subprocess.PIPE, text=True).stdout
        g("init", "-q")
        g("config", "user.email", "t@example.invalid")
        g("config", "user.name", "t")
        def w(path, text):
            full = os.path.join(d, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as fh:
                fh.write(text)
        for toc in gates.TOCS:
            w(toc, TOC % "1.3.0")
        w("CHANGELOG.md", CHANGELOG)
        w("docs/agent-integration.md", "doc: 1\ncheckthat: 1.3.0\n")
        w("schema/run-results.schema.json", json.dumps(SCHEMA))
        w("CheckThat/Model/Run.lua", "return 1\n")
        shutil.copytree(os.path.join(ROOT, "policy"), os.path.join(d, "policy"))
        w("tools/gates.py", "# a repository with the change gates\n")
        g("add", "-A")
        g("commit", "-q", "-m", "x")
        _TEMPLATE = (d, g("rev-parse", "HEAD").strip())
    return _TEMPLATE


class Repo:
    """A git repository with a base commit shaped like this one, and GATE_BASE set to that commit."""

    def __init__(self, test):
        tpl, base = _template_repo()
        self.dir = tempfile.mkdtemp()
        test.addCleanup(shutil.rmtree, self.dir, True)
        shutil.copytree(tpl, self.dir, dirs_exist_ok=True)
        env = mock.patch.dict(os.environ, {"GATE_BASE": base})
        env.start()
        test.addCleanup(env.stop)

    def git(self, *args):
        return subprocess.run(["git", "-C", self.dir] + list(args), check=True, stdout=subprocess.PIPE, text=True).stdout

    def write(self, path, text, stage=True):
        full = os.path.join(self.dir, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as fh:
            fh.write(text)
        if stage:
            self.git("add", path)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "x")

    def facts(self):
        return gates.facts(self.dir)


class Facts(unittest.TestCase):
    def test_contract_revision_uses_the_pr_base_and_index_across_checkpoints(self):
        r = Repo(self)
        path = "docs/agent-integration.md"
        r.write(path, "doc: 2\ncheckthat: 1.3.0\n")
        r.commit()
        r.write(path, "doc: 3\ncheckthat: 1.3.0\n")
        r.write(path, "doc: 4\n", stage=False)
        self.assertEqual(r.facts()["contract_doc"], {"base": 1, "head": 3})
        for invalid in ("", "doc: x\n", "doc: 2\ndoc: 3\n"):
            r.write(path, invalid)
            self.assertIsNone(r.facts()["contract_doc"]["head"])

    def test_a_staged_file_counts_and_an_unstaged_edit_does_not(self):
        r = Repo(self)
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.write("docs/agent-integration.md", "checkthat: 9.9.9\n", stage=False)
        f = r.facts()
        self.assertEqual(f["changed"], ["CheckThat/Model/Run.lua"])
        self.assertEqual(f["contract_version"], "1.3.0")

    def test_values_after_the_change_come_from_the_index(self):
        r = Repo(self)
        r.write(gates.TOCS[0], TOC % "1.4.0")
        r.write(gates.TOCS[1], TOC % "9.9.9", stage=False)
        f = r.facts()
        self.assertEqual(f["toc"], {gates.TOCS[0]: "1.4.0", gates.TOCS[1]: "1.3.0"})
        self.assertEqual(f["version"], {"base": "1.3.0", "head": "1.4.0", "changed": True, "raised": True, "major_raised": False})
        self.assertEqual((f["last_tag"], f["addon_since_tag"]), (None, []))

    def test_added_or_modified_leaves_out_a_deletion(self):
        r = Repo(self)
        r.write("tests/test_old.lua", "x\n")
        r.write("tests/fixtures/f.json", "{}\n")
        r.commit()
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()
        r.write("tests/test_old.lua", "y\n")
        r.write("tests/test_new.lua", "x\n")
        r.git("rm", "-q", "tests/fixtures/f.json")
        f = r.facts()
        self.assertEqual(f["added_or_modified"], ["tests/test_new.lua", "tests/test_old.lua"])
        self.assertEqual(f["changed"], ["tests/fixtures/f.json", "tests/test_new.lua", "tests/test_old.lua"])

    def test_a_committed_change_counts_against_the_base(self):
        r = Repo(self)
        r.write("tools/ct.py", "x\n")
        r.commit()
        self.assertEqual(r.facts()["changed"], ["tools/ct.py"])

    def test_the_same_tree_and_base_give_the_same_json(self):
        r = Repo(self)
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)
        a, b = json.dumps(r.facts(), sort_keys=True), json.dumps(r.facts(), sort_keys=True)
        self.assertEqual(a, b)
        self.assertEqual(json.loads(a)["active_changes"], ["add-thing"])

    def test_an_active_change_counts_from_the_index_or_a_folder_with_files(self):
        r = Repo(self)
        r.write("openspec/changes/add-thing/proposal.md", "x\n")
        os.rename(os.path.join(r.dir, "openspec", "changes", "add-thing"), os.path.join(r.dir, "openspec", "changes", "moved"))
        os.makedirs(os.path.join(r.dir, "openspec", "changes", "empty"))
        self.assertEqual(r.facts()["active_changes"], ["add-thing", "moved"])

    def test_the_archive_folder_is_not_an_active_change(self):
        r = Repo(self)
        os.makedirs(os.path.join(r.dir, "openspec", "changes", "archive", "old"))
        self.assertEqual(r.facts()["active_changes"], [])

    def test_a_non_ascii_path_is_read_as_written(self):
        # git quotes such a name without -z ("CheckThat/Locale/\303\251.lua"), so it would not match CheckThat/ (#455)
        r = Repo(self)
        r.write("tests/été.lua", "x\n")
        r.write("openspec/changes/café/proposal.md", "x\n")
        r.write("CheckThat/Locale/é.lua", "return 1\n")
        f = r.facts()
        self.assertEqual(f["changed"], ["CheckThat/Locale/é.lua", "openspec/changes/café/proposal.md", "tests/été.lua"])
        self.assertEqual(f["added_or_modified"], f["changed"])
        self.assertEqual(f["active_changes"], ["café"])
        r.git("tag", "v1.3.0", r.git("rev-parse", "HEAD").strip())
        self.assertEqual(r.facts()["addon_since_tag"], ["CheckThat/Locale/é.lua"])

    def test_the_contract_version_and_major_bump(self):
        r = Repo(self)
        for toc in gates.TOCS:
            r.write(toc, TOC % "2.0.0")
        f = r.facts()
        self.assertEqual(f["contract_version"], "1.3.0")
        self.assertTrue(f["version"]["major_raised"])

    def test_no_tag_means_no_last_tag_and_nothing_since_it(self):
        r = Repo(self)
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.git("tag", "x1.0")  # not a release tag
        r.git("tag", "vendor-drop")  # v, but no digit after it
        f = r.facts()
        self.assertEqual((f["last_tag"], f["addon_since_tag"]), (None, []))

    def test_tag_version_is_the_toc_version_at_the_last_release_tag(self):
        r = Repo(self)
        self.assertIsNone(r.facts()["tag_version"])  # no tag
        r.git("tag", "v1.3.0")
        r.write(gates.TOCS[0], TOC % "1.4.0")
        r.write(gates.TOCS[1], TOC % "1.4.0")
        f = r.facts()
        self.assertEqual((f["last_tag"], f["tag_version"], f["version"]["head"]), ("v1.3.0", "1.3.0", "1.4.0"))
        self.assertIs(f["version"]["raised"], True)

    def test_tag_version_is_null_when_the_tag_has_no_version_line(self):
        r = Repo(self)
        r.write(gates.TOCS[0], "## Interface: 11508\n## Title: CheckThat\n")
        r.commit()
        r.git("tag", "v1.3.1")
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()  # the tag is reachable from the base
        f = r.facts()
        self.assertEqual((f["last_tag"], f["tag_version"]), ("v1.3.1", None))
        r.git("rm", "-q", "-f", gates.TOCS[0])
        r.commit()
        r.git("tag", "v1.3.2")  # the TOC file is not in the tag at all
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()
        f = r.facts()
        self.assertEqual((f["last_tag"], f["tag_version"]), ("v1.3.2", None))

    def test_a_newer_tag_that_only_starts_with_v_is_not_the_last_release(self):
        r = Repo(self)
        r.git("tag", "v1.3.0")
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.commit()
        r.git("tag", "verified-2026")
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()
        f = r.facts()
        self.assertEqual((f["last_tag"], f["addon_since_tag"]), ("v1.3.0", ["CheckThat/Model/Run.lua"]))

    def test_addon_code_since_the_last_release_tag(self):
        r = Repo(self)
        r.git("tag", "v1.2.0")
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.commit()
        r.git("tag", "-a", "-m", "release", "v1.3.0")  # an annotated tag, newer than v1.2.0
        r.write("CheckThat/Model/Old.lua", "return 3\n")  # after the newest tag
        r.write(gates.TOCS[0], TOC % "1.3.1")  # a TOC file does not count
        r.write("tools/ct.py", "x\n")  # outside CheckThat/ does not count
        r.commit()
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()  # the base moved past the tag: the code is not in this change
        r.write(gates.TOCS[1], TOC % "1.3.1")
        f = r.facts()
        self.assertEqual(f["last_tag"], "v1.3.0")
        self.assertEqual(f["addon_since_tag"], ["CheckThat/Model/Old.lua"])
        self.assertEqual(f["changed"], [gates.TOCS[1]])

    def test_addon_since_tag_reads_the_index_and_ignores_a_tag_that_is_not_there(self):
        r = Repo(self)
        r.git("tag", "v1.3.0")
        r.write("CheckThat/Model/Run.lua", "return 2\n", stage=False)
        self.assertEqual(r.facts()["addon_since_tag"], [])  # not staged
        r.git("add", "CheckThat/Model/Run.lua")
        self.assertEqual(r.facts()["addon_since_tag"], ["CheckThat/Model/Run.lua"])
        r.git("reset", "-q", "--", "CheckThat/Model/Run.lua")
        self.assertEqual(r.facts()["addon_since_tag"], [])
        r.git("tag", "-d", "v1.3.0")
        self.assertEqual((r.facts()["last_tag"], r.facts()["addon_since_tag"]), (None, []))

    def test_deferrals_are_read_from_the_archived_design_the_change_adds(self):
        r = Repo(self)
        design = ("# Design\n\n## Non-Goals\n\n- Later work.\n- Tracked work (#12).\n  - a sub-point\n\n## Decisions\n\n"
                  "- A choice.\n- Issue to open: more tests.\n")
        r.write("openspec/changes/archive/2026-12-08-x/design.md", design)
        r.write("openspec/changes/archive/2026-12-08-x/proposal.md", "- Open an issue later.\n")
        r.write("openspec/changes/y/design.md", "## Non-Goals\n\n- Active change work.\n")
        r.write("openspec/changes/archive/2026-12-08-z/design.md", (
            "## Goals / Non-Goals\n\n**Non-Goals:**\n- Wrapped work,\n  tracked in #13.\n- None.\n"
            "### Later\n\n```sh\n# a comment, not a heading\n- not a bullet\n```\n- Unwrapped work.\n\n## Risks\n\n- A risk.\n"))
        self.assertEqual(r.facts()["deferrals"], [
            {"file": "openspec/changes/archive/2026-12-08-x/design.md", "line": 5, "kind": "no issue", "text": "- Later work."},
            {"file": "openspec/changes/archive/2026-12-08-x/design.md", "line": 12, "kind": "unopened", "text": "- Issue to open: more tests."},
            {"file": "openspec/changes/archive/2026-12-08-z/design.md", "line": 13, "kind": "no issue", "text": "- Unwrapped work."},
        ])
        r.commit()
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()
        self.assertEqual(r.facts()["deferrals"], [], "a design.md the change does not touch is not read")

    def test_a_bad_base_is_an_error(self):
        r = Repo(self)
        with mock.patch.dict(os.environ, {"GATE_BASE": "no-such-ref"}):
            with self.assertRaises(gates.GateError):
                r.facts()


class Schemas(unittest.TestCase):
    def changes(self, new):
        return gates.schema_changes(SCHEMA, new)

    def test_a_removed_key(self):
        new = {"type": "object", "required": ["steps"], "properties": {"steps": {"type": "array"}}}
        self.assertEqual(self.changes(new), [("removed", "/properties/runId")])

    def test_a_type_change(self):
        new = json.loads(json.dumps(SCHEMA))
        new["properties"]["runId"]["type"] = "integer"
        self.assertEqual(self.changes(new), [("retyped", "/properties/runId/type")])

    def test_a_new_required_name(self):
        new = json.loads(json.dumps(SCHEMA))
        new["required"].append("runId")
        self.assertEqual(self.changes(new), [("newly_required", "/required/runId")])

    def test_a_new_optional_key_is_no_change(self):
        new = json.loads(json.dumps(SCHEMA))
        new["properties"]["extra"] = {"type": "string"}
        self.assertEqual(self.changes(new), [])

    def test_property_names_are_not_keywords(self):
        # properties named "type" and "required" are names: a changed description is no retype, a removal is a removal
        old = {"type": "object", "properties": {"type": {"type": "string"}, "required": {"type": "boolean"}}}
        new = json.loads(json.dumps(old))
        new["properties"]["type"]["description"] = "now documented"
        self.assertEqual(gates.schema_changes(old, new), [])
        del new["properties"]["required"]
        self.assertEqual(gates.schema_changes(old, new), [("removed", "/properties/required")])
        new["properties"]["type"]["type"] = "integer"
        self.assertEqual(gates.schema_changes(old, new), [("removed", "/properties/required"), ("retyped", "/properties/type/type")])

    def test_a_boolean_schema_in_place_of_an_object_schema_is_a_retype(self):
        new = json.loads(json.dumps(SCHEMA))
        new["properties"]["runId"] = True
        self.assertEqual(self.changes(new), [("retyped", "/properties/runId")])
        old = {"type": "object", "properties": {"a": {"items": {"type": "string"}, "anyOf": [{"type": "string"}]}}}
        new = {"type": "object", "properties": {"a": {"items": False, "anyOf": [True]}}}
        self.assertEqual(gates.schema_changes(old, new), [("retyped", "/properties/a/anyOf/0"), ("retyped", "/properties/a/items")])

    def test_a_schema_that_accepted_anything_and_now_limits_it_is_tightened(self):
        # additionalProperties true or absent, then false: a reader that ignores unknown keys would reject a new key (#457)
        new = json.loads(json.dumps(SCHEMA))
        new["additionalProperties"] = False
        self.assertEqual(self.changes(new), [("tightened", "/additionalProperties")])
        old = {"type": "object", "additionalProperties": True, "properties": {"a": {"unevaluatedProperties": True}, "b": {"items": True}}}
        new = {"type": "object", "additionalProperties": {"type": "string"}, "properties": {"a": {"unevaluatedProperties": False}, "b": {"items": {}}}}
        self.assertEqual(gates.schema_changes(old, new), [("tightened", "/additionalProperties"), ("tightened", "/properties/a/unevaluatedProperties")])

    def test_a_schema_with_only_annotations_still_accepts_anything(self):
        old = {"type": "object", "properties": {"a": {"items": True}}}
        new = {"type": "object", "additionalProperties": {"description": "kept for later"}, "properties": {"a": {"items": {"title": "x", "$comment": "y"}}}}
        self.assertEqual(gates.schema_changes(old, new), [])

    def test_opening_a_closed_schema_is_no_change(self):
        old = {"type": "object", "additionalProperties": False, "properties": {"a": {"additionalProperties": False}}}
        new = {"type": "object", "properties": {"a": {"additionalProperties": True}}}
        self.assertEqual(gates.schema_changes(old, new), [])

    def test_definitions_and_nested_schemas_are_walked(self):
        old = {"$defs": {"step": {"type": "object", "required": ["id"], "properties": {"id": {"type": "string"}}}},
               "properties": {"steps": {"type": "array", "items": {"$ref": "#/$defs/step"}, "enum": [{"type": "x"}]}}}
        new = json.loads(json.dumps(old))
        new["$defs"]["step"]["required"].append("kind")
        new["$defs"]["step"]["properties"]["id"]["type"] = "integer"
        new["properties"]["steps"]["enum"] = [{"type": "y"}]
        self.assertEqual(gates.schema_changes(old, new), [("newly_required", "/$defs/step/required/kind"), ("retyped", "/$defs/step/properties/id/type")])
        del new["$defs"]["step"]
        del new["properties"]
        self.assertEqual(gates.schema_changes(old, new), [("removed", "/$defs/step"), ("removed", "/properties/steps")])

    def test_schema_facts_read_the_base_and_the_index(self):
        r = Repo(self)
        r.write("schema/run-results.schema.json", json.dumps({"type": "object", "properties": {"steps": {"type": "array"}}}))
        self.assertEqual(r.facts()["schemas"], [{"file": "schema/run-results.schema.json", "kind": "removed", "pointer": "/properties/runId"}])

    def test_a_removed_schema_file(self):
        r = Repo(self)
        r.git("rm", "-q", "schema/run-results.schema.json")
        self.assertEqual(r.facts()["schemas"], [{"file": "schema/run-results.schema.json", "kind": "removed", "pointer": ""}])


class Changelog(unittest.TestCase):
    def test_a_version_number_does_not_end_a_sentence(self):
        self.assertEqual(gates.sentences("Update to 1.3.0. The card shows 1.3.0 now."), ["Update to 1.3.0.", "The card shows 1.3.0 now."])
        self.assertEqual(gates.sentences("It was 1.3.0. it stays one."), ["It was 1.3.0. it stays one."])

    def test_an_abbreviation_does_not_end_a_sentence(self):
        self.assertEqual(gates.sentences("Use it e.g. Today it works."), ["Use it e.g. Today it works."])
        self.assertEqual(gates.sentences("Use it i.e. Now. It works."), ["Use it i.e. Now.", "It works."])

    def test_a_digit_a_slash_or_a_quote_starts_a_sentence(self):
        self.assertEqual(gates.sentences("The limit is 5. 20 runs stay."), ["The limit is 5.", "20 runs stay."])
        self.assertEqual(gates.sentences("Run it. /ct log shows it."), ["Run it.", "/ct log shows it."])
        self.assertEqual(gates.sentences('It shows "A". "B" stays.'), ['It shows "A".', '"B" stays.'])
        self.assertEqual(gates.sentences("Update to 1.3.0 now."), ["Update to 1.3.0 now."])

    def test_the_bold_title_is_its_own_sentence(self):
        self.assertEqual(gates.sentences("**Frame types.** \x60/ct census\x60 records them."), ["Frame types.", "\x60/ct census\x60 records them."])

    def test_a_new_section_lists_its_entries(self):
        r = Repo(self)
        long = " ".join(["Word"] + ["word"] * 22) + "."
        r.write("CHANGELOG.md", CHANGELOG.replace("## 1.3.0", "## 1.4.0\n\n- Fixed: **Bug.** " + long + "\n- Oops entry.\n\n## 1.3.0"))
        c = r.facts()["changelog"]
        self.assertEqual((c["top_version"], c["new_headings"], c["edited"]), ("1.4.0", ["1.4.0"], True))
        self.assertEqual([e["prefix"] for e in c["entries"]], ["Fixed", None])
        self.assertEqual([s["words"] for s in c["entries"][0]["sentences"]], [1, 23])
        self.assertEqual(c["entries"][0]["sentences"][1]["start"], "Word word word word word word")

    def changelog(self, section):
        r = Repo(self)
        r.write("CHANGELOG.md", CHANGELOG.replace("## 1.3.0", section + "\n## 1.3.0"))
        return r.facts()["changelog"]

    def test_every_line_that_is_not_a_dash_bullet_is_reported_as_other(self):
        c = self.changelog("## 1.4.0\n\n- New: **Good.** It works.\n* New: **Star.** Bullet.\n  - New: indented.\nA paragraph line.\n\n")
        self.assertEqual([e["text"] for e in c["entries"]], ["- New: **Good.** It works."])
        self.assertEqual(c["other"], [{"text": t, "section": "1.4.0"} for t in ("* New: **Star.** Bullet.", "  - New: indented.", "A paragraph line.")])
        self.assertEqual(c["empty_sections"], [])

    def test_a_new_section_without_a_line_is_empty(self):
        c = self.changelog("## 1.4.0\n\n")
        self.assertEqual((c["entries"], c["other"], c["empty_sections"]), ([], [], ["1.4.0"]))

    def test_every_new_section_is_read_not_only_the_top_one(self):
        c = self.changelog("## 1.4.0\n\n- New: top.\n\n## 1.3.5\n\n- Fixed: second.\ntext\n\n## 1.3.4\n")
        self.assertEqual(c["new_headings"], ["1.4.0", "1.3.5", "1.3.4"])
        self.assertEqual([(e["section"], e["prefix"]) for e in c["entries"]], [("1.4.0", "New"), ("1.3.5", "Fixed")])
        self.assertEqual(c["other"], [{"text": "text", "section": "1.3.5"}])
        self.assertEqual(c["empty_sections"], ["1.3.4"])

    def test_an_edit_in_a_released_section_lists_no_entries(self):
        r = Repo(self)
        r.write("CHANGELOG.md", CHANGELOG.replace("It works.", "It works well."))
        c = r.facts()["changelog"]
        self.assertEqual((c["new_headings"], c["entries"], c["other"], c["empty_sections"], c["edited"]), ([], [], [], [], True))


class Stamp(unittest.TestCase):
    parallel_methods = True

    def test_a_tree_that_changed_during_the_run_gets_no_stamp(self):
        r = Repo(self)
        before = gates.worktree_tree(r.dir)
        r.write("docs/notes.md", "edited during the run\n", stage=False)
        with mock.patch("sys.stderr", io.StringIO()) as err:
            self.assertEqual(gates.stamp(r.dir, 0, 0, before), 1)
        self.assertIn("changed while make verify ran", err.getvalue())
        self.assertFalse(os.path.exists(os.path.join(r.dir, gates.STAMP)))
        with mock.patch("sys.stdout", io.StringIO()):
            self.assertEqual(gates.stamp(r.dir, 0, 0, gates.worktree_tree(r.dir)), 0)

    def test_a_failed_run_leaves_no_stamp(self):
        r = Repo(self)
        with mock.patch("sys.stdout", io.StringIO()):
            self.assertEqual(gates.stamp(r.dir, 0, 0), 0)
        self.assertTrue(os.path.exists(os.path.join(r.dir, gates.STAMP)))
        with mock.patch("sys.stderr", io.StringIO()):
            self.assertEqual(gates.stamp(r.dir, 2, 0), 1)
        self.assertFalse(os.path.exists(os.path.join(r.dir, gates.STAMP)))

    def test_the_stamp_records_the_tree_and_an_edit_changes_it(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        with mock.patch("sys.stdout", io.StringIO()):
            gates.stamp(r.dir, 0, 0)
        with open(os.path.join(r.dir, gates.STAMP)) as fh:
            data = json.load(fh)
        self.assertEqual(sorted(data), ["check", "head", "test", "time", "tree"])
        self.assertEqual(data["tree"], r.git("rev-parse", "HEAD^{tree}").strip())
        self.assertIsNone(gates.stamp_problem(r.dir))
        r.write("tools/new.py", "x\n", stage=False)
        self.assertNotEqual(gates.worktree_tree(r.dir), data["tree"])
        r.commit()
        self.assertIn("make verify", gates.stamp_problem(r.dir))

    def test_a_skip_worktree_file_keeps_its_indexed_content(self):
        # the temporary index keeps the skip-worktree flag (#456): a local edit or removal of such a file is not in the tree,
        # as git add leaves it out of the real index; a sparse checkout's absent files are the same case
        r = Repo(self)
        r.git("update-index", "--skip-worktree", "CHANGELOG.md", "docs/agent-integration.md")
        r.write("CHANGELOG.md", "a local edit\n", stage=False)
        os.remove(os.path.join(r.dir, "docs", "agent-integration.md"))
        head = r.git("rev-parse", "HEAD^{tree}").strip()
        for add in ("-A", "-u"):
            self.assertEqual(gates.worktree_tree(r.dir, add), head, add)
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp, True)
        env = gates.temp_index(r.dir, tmp)
        gates.run_git(r.dir, ["add", "-A"], env)
        self.assertEqual(gates.run_git(r.dir, ["write-tree"], env), head, "the staged tree of a commit")

    def test_an_intent_to_add_file_stays_out_of_the_staged_tree(self):
        # git add -N records no blob: a commit leaves the file out, and git add -A takes its content (#456)
        # A name that reads as pathspec magic (:x) or a glob is a literal path; a file removed after git add -N is out of both trees.
        r = Repo(self)
        odd = "x[1].py" if os.name == "nt" else ":x[1].py"  # Windows file names cannot hold a colon
        for name in ("tools/new.py", odd, "tools/gone.py"):
            r.write(name, "x\n", stage=False)
        r.git("add", "-N", "tools/new.py", "tools/gone.py")
        r.git("add", "-N", ":(literal)" + odd)
        os.remove(os.path.join(r.dir, "tools", "gone.py"))
        self.assertEqual(gates.index_flags(r.dir), ([], sorted([odd, "tools/gone.py", "tools/new.py"])))
        tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp, True)
        env = gates.temp_index(r.dir, tmp)
        self.assertEqual(gates.run_git(r.dir, ["write-tree"], env), r.git("write-tree").strip())
        self.assertEqual(gates.index_flags(r.dir), ([], sorted([odd, "tools/gone.py", "tools/new.py"])), "the real index is untouched")
        tree = gates.worktree_tree(r.dir)
        for name in ("tools/new.py", odd):
            self.assertEqual(r.git("rev-parse", "%s:%s" % (tree, name)).strip(), r.git("hash-object", name).strip(), name)
        self.assertNotIn("gone.py", r.git("ls-tree", "-r", "--name-only", tree))

    def test_an_edit_of_the_same_size_right_after_the_index_is_written_is_in_the_tree(self):
        # A copied index can make a same-second, same-size edit look unchanged (#448): the tree must not depend on file times.
        r = Repo(self)
        for i in range(100):
            r.write("CheckThat/Model/Run.lua", "return %d\n" % (2 + i % 2))  # git add writes the index
            r.write("CheckThat/Model/Run.lua", "return %d\n" % (4 + i % 2), stage=False)
            want = r.git("hash-object", "CheckThat/Model/Run.lua").strip()
            for add in ("-A", "-u"):
                tree = gates.worktree_tree(r.dir, add)
                self.assertEqual(r.git("rev-parse", "%s:CheckThat/Model/Run.lua" % tree).strip(), want, "%s, round %d" % (add, i))


class HookBase:
    """Shared helpers for the Claude Code hook tests (split into focused classes so run_py_tests.py shards them across cores)."""

    def clone(self, r):
        """A second repository with the same base commit as r (and so the same GATE_BASE)."""
        dest = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, dest, True)
        subprocess.run(["git", "clone", "-q", r.dir, dest], check=True)
        subprocess.run(["git", "-C", dest, "config", "user.email", "t@example.invalid"], check=True)
        subprocess.run(["git", "-C", dest, "config", "user.name", "t"], check=True)
        return dest

    def bump(self, r):
        """Stage a release: the version in both TOC files, a changelog section and the contract."""
        for toc in gates.TOCS:
            r.write(toc, TOC % "1.4.0")
        r.write("CHANGELOG.md", CHANGELOG.replace("## 1.3.0", "## 1.4.0\n\n- New: **Other.** It works.\n\n## 1.3.0"))
        r.write("docs/agent-integration.md", "doc: 1\ncheckthat: 1.4.0\n")

    def tree_of(self, r, base, *paths):
        """The tree of base with paths added from the working copy, built on a temporary index."""
        folder = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, folder, True)
        env = dict(os.environ, GIT_INDEX_FILE=os.path.join(folder, "index"))
        for args in (["read-tree", base], ["add", "--"] + list(paths)):
            subprocess.run(["git", "-C", r.dir] + args, check=True, env=env)
        return subprocess.run(["git", "-C", r.dir, "write-tree"], check=True, env=env, stdout=subprocess.PIPE, text=True).stdout.strip()

    def run_hook(self, command, cwd, **event):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch("sys.stdout", out), mock.patch("sys.stderr", err):
            rc = gates.hook(io.StringIO(json.dumps(dict({"tool_name": "Bash", "tool_input": {"command": command}, "cwd": cwd}, **event))))
        return rc, out.getvalue(), err.getvalue()

    def stamp_for(self, r, tree):
        os.makedirs(os.path.join(r.dir, "build"), exist_ok=True)
        with open(os.path.join(r.dir, gates.STAMP), "w") as fh:
            json.dump({"tree": tree}, fh)

    MOVES = ("git pull", "git pull --rebase", "git merge other", "git rebase main", "git cherry-pick abc", "git revert abc", "git am p.patch")

    def moved_repo(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        return r

    def reason(self, kind, by):
        return ("This %s follows %s in the same command, which may move HEAD. The verification stamp covers the code from before %s. "
                "Approve only if %s brings nothing new; otherwise run %s, then make verify, then the %s." % (kind, by, by, by, by, kind))

    FAKE = ("import json, os, sys, time\n\ndef hook():\n    pass\n\n"
            "with open(sys.argv[0] + '.spec') as fh:\n    spec = json.load(fh)\n"
            "with open(sys.argv[0] + '.env', 'w') as fh:\n"
            "    json.dump({k: os.environ.get(k) for k in ('GATES_ONLY', 'GATES_DELEGATED', 'GATES_DEADLINE')}, fh)\n"
            "time.sleep(spec.get('sleep', 0))\nroot = os.environ.get('GATES_ONLY', '')\n"
            "sys.stdout.write(spec.get('stdout', '').replace('ROOT', root))\nsys.stderr.write(spec.get('stderr', '').replace('ROOT', root))\n"
            "sys.exit(spec.get('rc', 0))\n")

    def fake_gate(self, r, rc=0, stdout="", stderr="", sleep=0):
        """Give r a copy of the hook that records its environment and answers with rc, stdout and stderr (ROOT: its GATES_ONLY)."""
        r.write("tools/gates.py", self.FAKE)
        self.respond(r, rc, stdout, stderr, sleep)

    def respond(self, r, rc=0, stdout="", stderr="", sleep=0):
        with open(os.path.join(r.dir, "tools", "gates.py.spec"), "w") as fh:
            json.dump({"rc": rc, "stdout": stdout, "stderr": stderr, "sleep": sleep}, fh)

    def env_of(self, r):
        with open(os.path.join(r.dir, "tools", "gates.py.env")) as fh:
            return json.load(fh)

    def plain(self):
        d = tempfile.mkdtemp()  # a session folder outside any repository: the session hand-off does not run
        self.addCleanup(shutil.rmtree, d, True)
        return d

    def push_in(self, *repos):
        return " && ".join("cd %s && git push" % shlex.quote(r.dir) for r in repos)

    ASK = '{"systemMessage": "Change gate warnings:\\nW ROOT", "hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask", "permissionDecisionReason": "A ROOT."}}'


class HookParser(HookBase, unittest.TestCase):
    def test_the_command_shapes(self):
        cases = {
            "git status": set(),
            "git commit -m x": {"commit"},
            "git -C /x commit -m x": {"commit"},
            "git add -A && git commit -m 'a; git push'": {"commit"},
            'git commit -m "$(cat <<EOF\nmsg\nEOF\n)"': {"commit"},
            "make test\ngit push -u origin feat": {"push"},
            "FOO=1 git push": {"push"},
            "/usr/bin/git push": {"push"},
            "git tag": set(),
            "git tag -l": set(),
            "git tag --list 'v1*'": set(),
            "git tag v1.4.0": {"tag"},
            "git tag -a -m 'msg' v1.4.0": {"tag"},
            "echo git commit": set(),
            "git log --grep commit": set(),
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)

    def test_shell_keywords_wrappers_and_strings_are_read(self):
        cases = {
            "if make verify; then git push; fi": {"push"},
            "for r in origin; do git push $r; done": {"push"},
            "{ git push; }": {"push"},
            "! git push": {"push"},
            "while true; do git commit -m x; done": {"commit"},
            "bash -c 'git push'": {"push"},
            "sh -c \"git add -A && git tag v1\"": {"tag"},
            "bash -lc 'git commit -am x'": {"commit", "all"},
            "sudo git push": {"push"},
            "sudo -u root git push": {"push"},
            "env -i git push": {"push"},
            "env -u HOME FOO=1 git tag v1": {"tag"},
            "time -p git push": {"push"},
            "nice -n 5 git push": {"push"},
            "echo origin | xargs git push": {"push"},
            "echo origin | xargs -I {} git push {}": {"push"},
            "echo \x60git push\x60": {"push"},
            "gh release create v1.4.0 --notes x": {"tag"},
            "gh release list": set(),
            "gh release --repo o/r create v1.4.0": {"tag"},
            "gh -R o/r release create v1.4.0": {"tag"},
            "gh issue create --label release": set(),
            "gh pr create": set(),
            "bash script.sh": set(),
            "bash -c 'git status'": set(),
            "echo if git push": set(),
            "git commit -m x 2>&1": {"commit"},
            "git commit -m x > out.txt 2>&1 | tail -3": {"commit"},
            "git push 2>/dev/null": {"push"},
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)

    def test_a_redirection_is_not_a_commit_path(self):
        for command in ("git commit -m x 2>&1", "git commit -m x > out.txt 2>&1 | tail -3", "git commit -m x 2>/dev/null",
                        "git commit -m x &>/dev/null", "git commit -m x &>> log.txt", "git commit -m x &> log.txt", "git commit -m x >&2"):
            self.assertEqual(gates.git_steps(command, "/r"), [("commit", {"all": False, "paths": [], "include": False}, os.path.abspath("/r"))], command)

    def test_heredoc_bodies_are_skipped(self):
        cases = {
            "cat <<EOF\nDon't stop\nEOF\ngit push": {"push"},
            "cat <<'EOF'\nDon't git push\nEOF": set(),
            "cat <<-EOF\n\tgit push\n\tEOF\ngit tag v1": {"tag"},
            'cat <<"END" > f\nit\'s git push\nEND\ngit push': {"push"},
            "cat <<EOF\ngit push\nEOF": set(),
            "cat <<A <<B\ngit push\nA\ngit tag v1\nB\ngit commit -m x": {"commit"},
            "cat <<EOF\nEOF\n": set(),
            "echo $((1<<2)); git push": {"push"},
            'git commit -m "$(cat <<\'EOF\'\nit\'s here\nEOF\n)" && git push': {"commit", "push"},
            "cat <<END-MSG\ngit tag v1\nEND-MSG\ngit push": {"push"},  # a delimiter is any word, not only a name
            "cat <<END.1 > f\ngit push\nEND.1": set(),
            "cat <<\\EOF\ngit push\nEOF\ngit tag v1": {"tag"},
            "echo 'a << b'\ngit push": {"push"},  # << inside quotes starts no heredoc
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)

    def test_double_parentheses_are_arithmetic_only_when_they_close_together(self):
        cases = {
            "(( n = 1 << k ))\ngit push": {"push"},
            "if (( n << 2 > 4 )); then git push; fi": {"push"},
            "(( n = (1 << k) + 1 )) && git tag v1": {"tag"},
            "((git push); ls)": {"push"},  # two subshells
            "echo $((git tag v1; ls) | cat)": {"tag"},
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)

    def test_a_heredoc_or_here_string_that_a_shell_reads_is_read_as_commands(self):
        cases = {
            "bash <<'EOF'\ngit push\nEOF": {"push"},
            "sh <<EOF\ngit add -A\ngit commit -m x\nEOF": {"commit"},
            "cat <<EOF | sh\ngit tag v1\nEOF": {"tag"},
            "sudo bash -s <<-EOF\n\tgit push\n\tEOF": {"push"},
            'bash <<< "git push"': {"push"},
            "sh <<<'git tag v1'": {"tag"},
            "cat <<EOF > notes.txt\ngit push\nEOF": set(),  # data
            "bash build.sh\ncat <<EOF\ngit push\nEOF": set(),  # the shell is on another line
            "cat <<A | sh\ngit push\nA\ncat <<B\ngit tag v1\nB": {"push"},
            'grep x <<< "git push"': set(),
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)
        # the body runs in the folder of its line, and its cd ends with it
        steps = [(k, f.replace(os.path.abspath("/"), "/").replace(os.sep, "/")) for k, _, f in
                 gates.git_steps("cd /x && bash <<EOF\ncd y && git push\nEOF\ngit tag v1", "/s", isdir=lambda d: True)]
        self.assertEqual(steps, [("push", "/x/y"), ("tag", "/x")])

    def test_a_substitution_in_double_quotes_is_read_and_single_quotes_run_nothing(self):
        kinds = lambda command: [k for k, _, _ in gates.git_steps(command, "/s")]
        self.assertEqual(kinds('echo "$(git push)"'), ["push"])
        self.assertEqual(kinds('echo "now \x60git tag v1\x60 done"'), ["tag"])
        self.assertEqual(kinds('git commit -m "$(git push)"'), ["push", "commit"])
        self.assertEqual(kinds('git commit -m "push fix for $(date +%F) and $((1 + 2))"'), ["commit"])
        self.assertEqual(kinds("echo 'a \x60git push\x60 b $(git tag v1)'"), [])
        self.assertEqual(kinds('echo "it\'s $(git push)"'), ["push"])
        self.assertEqual(kinds('git commit -m "first line\n\nIt names git push and git tag v1.\n"'), ["commit"])
        self.assertEqual(kinds("git commit -m 'first line\n\ngit push; git tag v1' -m \"more\ngit push\""), ["commit"])

    def test_a_message_from_a_heredoc_in_double_quotes_is_one_argument_whatever_it_holds(self):
        message = 'git commit -m "$(cat <<\'EOF\'\n%s\nEOF\n)"'
        bodies = ('Fix "foo bar" handling', 'One " alone', 'Handle "a && git push" lines; git tag v1', "1) first (and :) more", "it's (not \"done",
                  "Run $(git push) and \x60git tag v1\x60 by hand", "<<EOF2 is no heredoc here\ngit push")
        for body in bodies:
            command = message % body
            want = [("commit", {"all": False, "paths": [], "include": False}, os.path.abspath("/s"))]
            self.assertEqual(gates.git_steps(command, "/s"), want, body)
            self.assertEqual(gates.git_steps(command + " && git push", "/s"), want + [("push", None, os.path.abspath("/s"))], body)
        # a quoted substitution that is no heredoc keeps its own quotes
        self.assertEqual(gates.git_actions('echo "$(echo "a; git push")"; git tag v1'), {"tag"})
        self.assertEqual(gates.git_actions('echo "$(git log -1 --format="%s (%h)")" && git push'), {"push"})
        self.assertEqual(gates.git_actions('x="$(echo \')\')"; git push'), {"push"})
        self.assertEqual(gates.git_actions('echo "$(git tag v1'), {"tag"})  # not closed: read to the end
        # a ) in quotes or after a backslash does not close it
        for command in ('echo "$(echo \')\'; git tag v1)"', 'echo "$(echo \\); git tag v1)"', 'echo "$(echo "a\\")"; git tag v1)"'):
            self.assertEqual(gates.git_actions(command), {"tag"}, command)

    def test_a_guess_needs_git_as_a_command_word_in_a_command_the_parser_did_not_read(self):
        guess = lambda command: [k for k, _, _ in gates.git_steps(command, "/s") if k != "moves"]
        for command in ("git stash push -m wip", "git log --oneline | grep commit", "ls .git/hooks | grep push", "git fetch origin tag v1.3.0",
                        "git config push.default current", "git diff -- .pre-commit-config.yaml", "make test  # then git push",
                        "git log --grep push", "cat .git/config | grep tag", "ls tools/git-push.sh", "cat docs/git.md | grep push",
                        'grep -rn "git push" docs', "echo 'git tag v1' > notes.txt", "echo legit push", "grep -n x .git/config tag", "ls my.git push", "wc -l docs/git.md commit",
                        "echo 'line one\ngit push' > notes.txt", 'printf "%s" "a\ngit tag v1\n"', "gh pr create --title 'git push fix'", "echo github release create"):
            self.assertEqual(guess(command), [], command)
        for command in ("timeout 60 git push", "git status; timeout 60 git push", 'eval "git push"', "eval 'git tag v1'", "su -c 'git commit -m x' dev",
                        "timeout 9 /usr/bin/git push", "watch -n 5 git push", "timeout 9 gh release create v1", "timeout 9 gh release -R o/r create v1", "X=$Y timeout 9 git tag v1",
                        "find . -name x -exec git commit -m x ;"):
            self.assertEqual(guess(command), ["guess"], command)
        self.assertEqual(guess("git commit -m x && timeout 9 git push"), ["commit", "guess"])
        # git behind a command the parser does not know, with no gated word: it may stage anything
        for command in ("timeout 9 git add -A", "timeout 9 git commit-graph write", "timeout 9 git log origin/push", "eval 'git mv a b'"):
            self.assertEqual([s for s in gates.git_steps(command, "/s") if s[0] != "moves"], [("add", None, os.path.abspath("/s"))], command)
        self.assertEqual(gates.git_steps("cd /x && timeout 9 git push", "/s", isdir=lambda d: True)[0][2], os.path.abspath("/x"))  # where it runs

    def test_staging_the_hook_cannot_replay_is_an_add_without_arguments(self):
        cases = {
            "git stage -A": [("add", ["-A"])],
            "git mv a b && git commit -m x": [("add", None), ("commit", [])],
            "git rm -q a; git commit -m x": [("add", None), ("commit", [])],
            "git apply --cached p.diff": [("add", None)],
            "git update-index --add a": [("add", None)],
            "git stash pop": [("add", None)],
            "git stash push -m wip": [],
            "git ls-files -m | xargs git add": [("add", None)],
            "git ls-files -m | xargs -n 1 git commit -m x": [("add", None), ("commit", [])],
            "git add --pathspec-from-file=list.txt": [("add", None)],
            "git commit --pathspec-from-file=list.txt -m x": [("add", None), ("commit", [])],
            "git commit --pathspec-from-file list.txt -m x": [("add", None), ("commit", [])],
            "git add -p": [("add", None)],
            "git add --interactive": [("add", None)],
            "git commit -p -m x": [("add", None), ("commit", [])],
            "git commit -i -m x a.txt": [("commit", ["a.txt"])],
            "git checkout other -- a.txt && git commit -m x": [("add", None), ("commit", [])],
            "git checkout other a.txt": [("add", None)],
            "git checkout -b fix && git commit -m x": [("commit", [])],  # a change of branch keeps the index
            "git checkout -b fix origin/main": [],
            "git checkout main": [],
            "git switch -c fix": [],
            "git restore --source=other --staged a.txt": [("add", None)],
            "git reset -q HEAD~1": [("add", None)],
            "git merge --squash other && git commit -m x": [("add", None), ("commit", [])],
            "git cherry-pick -n abc123": [("add", None)],
            "git revert -n abc123": [("add", None)],
            "git read-tree other": [("add", None)],
        }
        for command, want in cases.items():
            got = [(k, d["paths"] if k == "commit" else d) for k, d, _ in gates.git_steps(command, "/s") if k != "moves"]
            self.assertEqual(got, want, command)

    def test_continuations_comments_here_strings_and_arithmetic_are_read(self):
        cases = {
            "git add -A && \\\ngit commit -m x && \\\ngit push": {"commit", "push"},
            'git commit \\\n  -m "message"': {"commit"},
            "echo done # it's fine\ngit commit -m x\ngit push": {"commit", "push"},
            "git status # git push": set(),
            "echo a#b; git push": {"push"},
            'grep x <<< "$var"\ngit commit -m x': {"commit"},
            "echo $((1<<x))\ngit push": {"push"},
            "echo $(( (1<<x) + 1 ))\ngit push": {"push"},
            'git tag -a -m "<release> notes" v1.2.3': {"tag"},
            "git commit -m '>x' && git push": {"commit", "push"},
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)
        # a quoted argument that begins with < or > stays an argument; an unquoted redirection does not
        self.assertEqual(gates.git_steps('git commit -m x ">a b" >out', "/r"),
                         [("commit", {"all": False, "paths": [">a b"], "include": False}, os.path.abspath("/r"))])
        self.assertEqual(gates.git_steps('git commit -m x >"out file"', "/r"),
                         [("commit", {"all": False, "paths": [], "include": False}, os.path.abspath("/r"))])

    def test_each_step_runs_in_the_folder_the_line_moved_to(self):
        def steps(command, there=True):
            return [(k, d.replace(os.path.abspath("/"), "/").replace(os.sep, "/")) for k, _, d in gates.git_steps(command, "/s/main", isdir=lambda d: there)]

        self.assertEqual(steps("cd /x && git commit -m a; git push"), [("commit", "/x"), ("push", "/x")])
        self.assertEqual(steps("cd ../other; git tag v1"), [("tag", "/s/other")])
        self.assertEqual(steps("git -C ../w push && git push"), [("push", "/s/w"), ("push", "/s/main")])
        self.assertEqual(steps("cd /x && git -C y -C z push"), [("push", "/x/y/z")])
        self.assertEqual(steps("cd /x && cd sub && git push"), [("push", "/x/sub")])
        self.assertEqual(steps("cd /x && git push; cd $D && git push; cd - && git tag v1"),
                         [("push", "/x"), ("push", "/s/main"), ("tag", "/s/main")])
        self.assertEqual(steps("cd /x && bash -c 'git push'"), [("push", "/x")])
        self.assertEqual(steps("git -C /x add a && gh release create v1"), [("add", "/x"), ("tag", "/s/main")])
        # a cd that may not take effect, or that ran inside ( ) or backticks, does not carry over
        self.assertEqual(steps("(cd /x && ls); git push"), [("push", "/s/main")])
        # before || exit or || return the line goes on only when the cd worked; a cd before ; counts when its folder exists
        for command in ("cd /x || exit 1; git push", "cd /x || return\ngit push", "cd /x || { exit 1; }; git push"):
            self.assertEqual(steps(command, False), [("push", "/x")], command)
        self.assertEqual(steps("cd /x || true; git push", False), [("push", "/s/main")])
        self.assertEqual(steps("cd /x || true; git push"), [("push", "/x")])
        self.assertEqual(steps("cd /x; git push", False), [("push", "/s/main")])
        self.assertEqual(steps("cd /x\ngit push", False), [("push", "/s/main")])
        self.assertEqual(steps("cd /x && git push", False), [("push", "/x")])  # the line makes /x, or stops at the cd
        self.assertEqual(steps("cd /x | cat; git push; cd /y & git tag v1"), [("push", "/s/main"), ("tag", "/s/main")])
        # pushd moves like cd, and popd goes back
        self.assertEqual(steps("pushd /x && git push && popd && git tag v1"), [("push", "/x"), ("tag", "/s/main")])
        self.assertEqual(steps("pushd /x; pushd y; git push; popd; git tag v1; popd; git push"), [("push", "/x/y"), ("tag", "/x"), ("push", "/s/main")])
        self.assertEqual(steps("cd /x; pushd /y; git push; popd; git push; popd; git tag v1"), [("push", "/y"), ("push", "/x"), ("tag", "/s/main")])
        self.assertEqual(steps("cd /x; pushd; git push"), [("push", "/s/main")])  # pushd alone swaps: not followed
        self.assertEqual(steps("cd /x; pushd +1; git push"), [("push", "/s/main")])
        self.assertEqual(steps("pushd /x; git push", False), [("push", "/s/main")])
        self.assertEqual(steps("cd /x | cat; git push"), [("push", "/s/main")])
        self.assertEqual(steps("cd /x & git push"), [("push", "/s/main")])
        self.assertEqual(steps("cd /x && (cd y; git push); git tag v1"), [("push", "/x/y"), ("tag", "/x")])
        self.assertEqual(steps("echo \x60cd /x && git push\x60; git tag v1"), [("push", "/x"), ("tag", "/s/main")])
        self.assertEqual(steps("echo $(cd /x && git push); git tag v1"), [("push", "/x"), ("tag", "/s/main")])
        self.assertEqual(steps("cd /x 2>&1 && git push"), [("push", "/x")])
        self.assertEqual(steps("cd /x/* && git push"), [("push", "/s/main")])

class HookStaging(HookBase, unittest.TestCase):
    parallel_methods = True

    def test_a_folder_without_the_change_gates_is_not_judged(self):
        r = Repo(self)
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)
        plain = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, plain, True)
        subprocess.run(["git", "init", "-q", plain], check=True)
        for command in ("cd %s && git commit -m x" % shlex.quote(plain), "git -C %s push" % shlex.quote(plain)):
            self.assertEqual(self.run_hook(command, r.dir), (0, "", ""), command)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_line_the_parser_cannot_read_is_judged_as_a_commit_and_a_push(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        plain = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, plain, True)
        gone = os.path.join(tempfile.gettempdir(), "no-such-folder-for-gates")
        commands = ["timeout 60 git push", 'eval "git push"', 'echo "$(git push)"', "/opt/homebrew/bin/gh release create v1",
                    "(cd %s && ls); git commit -m x; git push" % shlex.quote(plain), "cd %s; git push" % shlex.quote(gone),
                    "bash <<'EOF'\ngit push\nEOF", "cat <<END-1 | sh\ngit push\nEND-1", "git status; timeout 9 git push", 'sh -c "cd /; $CMD"; eval "git tag v1"',
                    "git tag -l && eval 'git push'", "timeout 9 \\\ngit push", "git commit -m x \\\n  && timeout 9 git push"]
        for command in commands:
            rc, _, err = self.run_hook(command, r.dir)  # no stamp
            self.assertEqual(rc, 2, command)
            self.assertIn("no verification stamp", err, command)
        self.stamp_for(r, "0" * 40)
        for command in commands:
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("another tree", err, command)
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        for command in commands:
            self.assertEqual(self.run_hook(command, r.dir)[0], 0, command)
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)  # a rule that denies
        for command in commands:
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("G1:", err, command)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_message_or_quoted_text_that_names_push_or_tag_is_no_guess(self):
        r = Repo(self)  # no stamp: a guessed push would block
        for command in ('git commit -m "Fix push and tag handling"', "git commit -am 'push the tag'",
                        'git commit --message="tag it, push it"', 'git commit -m "push fix for $(date +%F)"', 'grep -rn "git push" docs', "echo 'git tag v1' > notes.txt"):
            self.assertEqual(self.run_hook(command, r.dir)[0], 0, command)
        for command in ("bash -c 'git push'", 'eval "git push"', 'echo "$(git push)"'):
            self.assertEqual(self.run_hook(command, r.dir)[0], 2, command)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_guessed_line_is_judged_on_the_working_copy_and_accepts_three_trees(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        head = r.git("rev-parse", "HEAD^{tree}").strip()
        r.write("notes.txt", "staged\n")
        index = r.git("write-tree").strip()
        r.write("later.txt", "unstaged\n", stage=False)
        work = gates.worktree_tree(r.dir)
        self.assertEqual(len({head, index, work}), 3)
        for tree in (head, index, work):
            self.stamp_for(r, tree)
            self.assertEqual(self.run_hook("timeout 60 git push", r.dir)[0], 0, tree)
        self.stamp_for(r, "0" * 40)
        self.assertEqual(self.run_hook("timeout 60 git push", r.dir)[0], 2)
        self.stamp_for(r, work)
        r.write("CheckThat/Model/Run.lua", "return 2\n", stage=False)  # the working copy has code and no test
        rc, _, err = self.run_hook("eval 'git push'", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("G6:", err)
        self.assertEqual(r.git("diff", "--cached", "--name-only"), "notes.txt\n")  # the real index is untouched
        self.assertEqual(self.run_hook("git status", r.dir), (0, "", ""))
        self.assertEqual(self.run_hook("ls", r.dir), (0, "", ""))
        self.assertEqual(self.run_hook("git tag -l", r.dir), (0, "", ""))
        self.assertEqual(self.run_hook("echo git log --oneline", r.dir), (0, "", ""))

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_every_commit_of_a_line_counts_and_the_final_state_is_judged(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        self.bump(r)
        r.write("CheckThat/Model/Run.lua", "return 2\n", stage=False)
        r.write("tests/test_x.lua", "x\n", stage=False)
        first, second = "git commit -m a && git add CheckThat/Model/Run.lua", "git add tests/test_x.lua && git commit -m b"
        rc, _, err = self.run_hook("git commit -m a && git add CheckThat/Model/Run.lua && git commit -m b", r.dir)  # code, no test
        self.assertEqual(rc, 2)
        self.assertIn("G6:", err)
        line = "%s && %s" % (first, second)
        self.assertEqual(self.run_hook(line, r.dir)[0], 0)  # the first commit alone would fail G2, the final state passes
        self.assertEqual(self.run_hook(line + " && git push", r.dir)[0], 2)  # no stamp
        self.stamp_for(r, gates.worktree_tree(r.dir))
        self.assertEqual(self.run_hook(line + " && git push", r.dir)[0], 0)
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        self.assertEqual(self.run_hook(line + " && git push", r.dir)[0], 2)  # the stamp is for HEAD, the push sends the new tree
        self.assertEqual(r.git("diff", "--cached", "--name-only").count("Run.lua"), 0)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_commit_with_paths_records_head_plus_those_paths(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        r.write("CheckThat/New.lua", "return 1\n")  # staged, no test: a commit of it would be denied
        r.write("README.md", "x\n", stage=False)
        self.assertEqual(self.run_hook("git commit -m readme README.md", r.dir), (0, "", ""))
        self.assertEqual(self.run_hook("git commit -m readme -o README.md", r.dir), (0, "", ""))
        rc, _, err = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("G6:", err)
        rc, _, err = self.run_hook("git commit -i -m readme README.md", r.dir)  # -i: the index plus the paths
        self.assertEqual(rc, 2)
        self.assertIn("G6:", err)
        self.assertEqual(r.git("diff", "--cached", "--name-only"), "CheckThat/New.lua\n")

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_staged_test_does_not_satisfy_a_commit_that_leaves_it_out(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        self.bump(r)
        r.write("tests/test_a.lua", "x\n")
        r.write("CheckThat/Model/Run.lua", "return 2\n", stage=False)
        rc, _, err = self.run_hook("git commit -m x CheckThat/Model/Run.lua", r.dir)  # HEAD plus Run.lua: no bump, no test
        self.assertEqual(rc, 2)
        self.assertIn("G6:", err)
        self.assertEqual(self.run_hook("git commit -i -m x CheckThat/Model/Run.lua", r.dir), (0, "", ""))
        self.assertEqual(self.run_hook("git commit -a -m x", r.dir), (0, "", ""))

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_push_after_a_commit_with_paths_needs_a_stamp_for_head_plus_those_paths(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        head = r.git("rev-parse", "HEAD^{tree}").strip()
        r.write("staged.txt", "s\n")
        r.write("README.md", "x\n", stage=False)
        command = "git commit -m x README.md && git push"
        self.stamp_for(r, self.tree_of(r, head, "staged.txt", "README.md"))  # the index plus the paths: not what the commit records
        self.assertEqual(self.run_hook(command, r.dir)[0], 2)
        self.stamp_for(r, self.tree_of(r, head, "README.md"))
        self.assertEqual(self.run_hook(command, r.dir)[0], 0)
        self.assertEqual(self.run_hook("git commit -i -m x README.md && git push", r.dir)[0], 2)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_commit_in_another_repository_is_judged_by_that_repository(self):
        r = Repo(self)
        other = self.clone(r)
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)  # blocks commits in r only
        self.assertEqual(self.run_hook("git commit -m x", r.dir)[0], 2)
        for command in ("cd %s && git commit -m x" % shlex.quote(other), "git -C %s commit -m x" % shlex.quote(other)):
            self.assertEqual(self.run_hook(command, r.dir)[0], 0, command)
        os.makedirs(os.path.join(other, "openspec", "changes", "in-other"))
        with open(os.path.join(other, "openspec", "changes", "in-other", "proposal.md"), "w") as fh:
            fh.write("x\n")
        shutil.rmtree(os.path.join(r.dir, "openspec"))
        for command in ("cd %s && git commit -m x" % shlex.quote(other), "git -C %s commit -m x" % shlex.quote(other)):
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("in-other", err)
            self.assertIn(os.path.realpath(other).replace(os.sep, "/"), err)  # git names folders with /
        self.assertEqual(self.run_hook("git commit -m x", r.dir)[0], 0)
        self.assertEqual(self.run_hook("cd %s && git commit -m x; cd %s && git commit -m y" % (shlex.quote(r.dir), shlex.quote(other)), r.dir)[0], 2)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_cd_that_fails_leaves_the_step_in_the_session_repository_unless_the_line_stops_there(self):
        r = Repo(self)
        gone = shlex.quote(os.path.join(tempfile.gettempdir(), "no-such-folder-for-gates"))
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)  # blocks commits in r
        for command in ("cd %s; git commit -m x" % gone, "cd %s\ngit commit -m x" % gone, "cd %s || true; git commit -m x" % gone,
                        "pushd %s; git commit -m x" % gone):
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("G1:", err, command)
        # the line stops at the failed cd, or git fails in the missing folder: nothing runs in r
        for command in ("cd %s && git commit -m x" % gone, "cd %s || exit 1; git commit -m x" % gone, "git -C %s commit -m x" % gone,
                        "cd %s && git push" % gone, "git -C %s push" % gone):
            self.assertEqual(self.run_hook(command, r.dir), (0, "", ""), command)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_folder_the_line_makes_is_judged_by_the_repository_around_it(self):
        r = Repo(self)
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)  # blocks commits in r
        outside = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, outside, True)
        new = shlex.quote(os.path.join(outside, "new", "repo"))
        line = "mkdir -p %s && cd %s && git init -q && git add . && git commit -m init"
        self.assertEqual(self.run_hook(line % (new, new), r.dir), (0, "", ""))  # no repository around it: nothing to gate
        inside = shlex.quote(os.path.join(r.dir, "docs", "new"))
        rc, _, err = self.run_hook("mkdir -p %s && cd %s && git add . && git commit -m x" % (inside, inside), r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("G1:", err)  # judged in r, and the add that cannot run there yet is no error
        self.assertNotIn("could not run", err)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_read_only_lines_pass_while_a_change_is_active(self):
        r = Repo(self)
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)  # a guess would block with G1
        for command in ("git stash push -m wip", "git log --oneline | grep commit", "ls .git/hooks | grep push", "git fetch origin tag v1.3.0",
                        "git config push.default current", "git diff -- .pre-commit-config.yaml", "make test  # then git push",
                        "git log --grep push", "echo 'a \x60git push\x60 b'", "cat <<EOF > notes.txt\ngit push\nEOF", "(( n = 1 << k )); echo $n",
                        "git add -A", "git mv a b", "git ls-files -m | xargs git add"):
            self.assertEqual(self.run_hook(command, r.dir), (0, "", ""), command)
        for command in ("timeout 9 git push", "git status; timeout 9 git push", 'echo "$(git push)"', 'git commit -m "a\n\ngit push"'):
            self.assertEqual(self.run_hook(command, r.dir)[0], 2, command)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_push_or_tag_alone_is_judged_on_head_not_on_what_is_staged(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        r.write("CheckThat/New.lua", "return 1\n")  # staged code without a test: a commit of it is denied
        for command in ("git push", "git tag v9", "gh release create v9"):
            self.assertEqual(self.run_hook(command, r.dir), (0, "", ""), command)
        self.assertEqual(self.run_hook("git commit -m x", r.dir)[0], 2)
        self.assertEqual(r.git("diff", "--cached", "--name-only"), "CheckThat/New.lua\n")
        r.git("commit", "-q", "-m", "code without a test")  # in HEAD now: the push sends it
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        rc, _, err = self.run_hook("git push", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("G6:", err)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_staging_the_hook_cannot_replay_is_judged_as_the_working_copy(self):
        r = Repo(self)
        r.write("CheckThat/New.lua", "return 1\n", stage=False)  # code without a test: a commit of it is denied
        r.write("README.md", "x\n", stage=False)
        blocked = ('git add "$f" && git commit -m x', "git add $(cat list) && git commit -m x", "git add {README,OTHER}.md && git commit -m x",
                   "git add ~/x && git commit -m x", "git add no-such-file && git commit -m x", "git stage -A && git commit -m x",
                   "git ls-files -o | xargs git add && git commit -m x", "git mv README.md R.md; git commit -m x",
                   "git commit --pathspec-from-file=list -m x", 'git commit -m x "$f"', "git commit -m x -- no-such-file",
                   "timeout 9 git add README.md && git commit -m x", "git checkout other -- CheckThat/New.lua && git commit -m x",
                   "git merge --squash other && git commit -m x", "git cherry-pick -n other && git commit -m x",
                   "git add -p && git commit -m x")
        for command in blocked:
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("G6:", err, command)
            self.assertNotIn("could not run", err, command)
        for command in ("git add README.md && git commit -m x", "git commit -m x README.md", "git add 'READ*' && git commit -m x",
                        "git add README.md && git commit -m x &>/dev/null", "git checkout -b fix && git add README.md && git commit -m x"):
            self.assertEqual(self.run_hook(command, r.dir), (0, "", ""), command)  # an add the hook can replay stays exact
        self.assertEqual(r.git("diff", "--cached", "--name-only"), "")  # the real index is untouched

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_push_in_another_repository_needs_that_repositorys_stamp(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        other = self.clone(r)
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())  # a stamp for r only
        self.assertEqual(self.run_hook("git push", r.dir)[0], 0)
        for command in ("cd %s && git push" % shlex.quote(other), "git -C %s tag v1" % shlex.quote(other)):
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("run make verify", err)
        os.makedirs(os.path.join(other, "build"), exist_ok=True)
        with open(os.path.join(other, gates.STAMP), "w") as fh:
            json.dump({"tree": subprocess.run(["git", "-C", other, "rev-parse", "HEAD^{tree}"], stdout=subprocess.PIPE, text=True).stdout.strip()}, fh)
        os.remove(os.path.join(r.dir, gates.STAMP))
        self.assertEqual(self.run_hook("cd %s && git push" % shlex.quote(other), r.dir)[0], 0)
        self.assertEqual(self.run_hook("git push", r.dir)[0], 2)

class HookStamp(HookBase, unittest.TestCase):
    def test_other_commands_pass_through(self):
        r = Repo(self)
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)
        for command in ("git status", "git tag -l", "ls"):
            self.assertEqual(self.run_hook(command, r.dir), (0, "", ""), command)

    def test_a_missing_conftest_blocks_with_the_install_command(self):
        r = Repo(self)
        with mock.patch("shutil.which", return_value=None):
            rc, _, err = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("brew install conftest", err)

    def test_broken_facts_block(self):
        r = Repo(self)
        with mock.patch.dict(os.environ, {"GATE_BASE": "no-such-ref"}):
            rc, _, err = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("gate facts failed", err)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_an_active_change_blocks_a_commit_until_archived(self):
        r = Repo(self)
        change = os.path.join(r.dir, "openspec", "changes", "add-thing")
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)
        rc, _, err = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("G1:", err)
        self.assertIn("add-thing", err)
        shutil.rmtree(change)
        self.assertEqual(self.run_hook("git commit -m x", r.dir)[0], 0)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_push_and_tag_need_a_current_stamp(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        for command in ("git push", "git tag v1"):
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("run make verify", err)
        with mock.patch("sys.stdout", io.StringIO()):
            gates.stamp(r.dir, 0, 0)
        self.assertEqual(self.run_hook("git push", r.dir)[0], 0)
        self.assertEqual(self.run_hook("git commit -m x", r.dir)[0], 0)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_commit_and_push_in_one_command_need_a_stamp_for_the_new_tree(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        head = r.git("rev-parse", "HEAD^{tree}").strip()
        r.write("notes.txt", "staged\n")
        command = "git commit -m x && git push"
        self.stamp_for(r, head)
        rc, _, err = self.run_hook(command, r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("another tree", err)
        self.stamp_for(r, r.git("write-tree").strip())
        self.assertEqual(self.run_hook(command, r.dir)[0], 0)
        self.assertEqual(self.run_hook("git push", r.dir)[0], 2)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_commit_all_and_push_count_tracked_edits_but_not_untracked_files(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        r.write("docs/agent-integration.md", "doc: 2\ncheckthat: 1.3.0\n", stage=False)
        r.write("other.txt", "untracked\n", stage=False)
        self.stamp_for(r, r.git("write-tree").strip())
        for command in ("git commit -am x && git push", "git commit --all -m x && git tag v1"):
            self.assertEqual(self.run_hook(command, r.dir)[0], 2, command)
        self.stamp_for(r, gates.worktree_tree(r.dir, "-u"))
        for command in ("git commit -am x && git push", "git commit --all -m x && git tag v1"):
            self.assertEqual(self.run_hook(command, r.dir)[0], 0, command)
        self.assertEqual(self.run_hook("git commit -m x && git push", r.dir)[0], 2)

class HookMoves(HookBase, unittest.TestCase):
    parallel_methods = True

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_push_or_tag_after_a_command_that_moves_head_asks_where_a_person_can_answer(self):
        r = self.moved_repo()
        self.assertEqual(gates.check(r.dir), (0, "", ""))
        with mock.patch.object(gates, "check", return_value=(0, "", "")):
            for command in self.MOVES:
                sub = " ".join(command.split()[:2])
                for mode in ("default", "acceptEdits", "plan", "auto"):
                    for send, kind in (("git push", "push"), ("git tag v1", "tag"), ("gh release create v1", "tag")):
                        line = "%s && %s" % (command, send)
                        rc, out, err = self.run_hook(line, r.dir, permission_mode=mode)
                        self.assertEqual((rc, err), (0, ""), (line, mode))
                        want = {"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask",
                                                       "permissionDecisionReason": self.reason(kind, sub)}}
                        self.assertEqual(json.loads(out), want, (line, mode))
                        self.assertEqual(out.count("\n"), 1)  # one JSON object

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_the_ask_becomes_a_block_where_no_person_may_answer(self):
        r = self.moved_repo()
        self.assertEqual(gates.check(r.dir), (0, "", ""))
        with mock.patch.object(gates, "check", return_value=(0, "", "")):
            for command in self.MOVES:
                line = command + " && git push"
                for event in ({"permission_mode": "bypassPermissions"}, {"permission_mode": "dontAsk"}, {}, {"permission_mode": "other"},
                              {"permission_mode": None}, {"permission_mode": "default", "agent_id": "a1"}):
                    rc, out, err = self.run_hook(line, r.dir, **event)
                    self.assertEqual((rc, out), (2, ""), (line, event))
                    self.assertEqual(err.strip(), self.reason("push", " ".join(command.split()[:2])), (line, event))

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_deny_after_a_command_that_moves_head_still_blocks_and_is_never_an_ask(self):
        r = self.moved_repo()
        os.remove(os.path.join(r.dir, gates.STAMP))
        rc, out, err = self.run_hook("git pull && git push", r.dir, permission_mode="default")
        self.assertEqual((rc, out), (2, ""))
        self.assertIn("run make verify", err)
        self.assertNotIn("follows git pull", err)
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        r.write("openspec/changes/add-thing/proposal.md", "x\n", stage=False)  # a rule deny, with a current stamp
        rc, out, err = self.run_hook("git rebase main && git push", r.dir, permission_mode="default")
        self.assertEqual((rc, out), (2, ""))
        self.assertIn("G1:", err)
        self.assertNotIn("follows git rebase", err)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_commands_that_do_not_move_head_keep_their_result(self):
        r = self.moved_repo()
        for line in ("git push", "git pull", "git tag v1", "git merge other", "git push && git pull", "git push && git switch main"):
            self.assertEqual(self.run_hook(line, r.dir, permission_mode="default"), (0, "", ""), line)
        self.assertEqual(self.run_hook("git commit -m x && git push", r.dir, permission_mode="default")[0], 0)

    ASK_LINES = {  # line -> the command the reason names
        "git pull && timeout 60 git push": "git pull", "git pull && eval 'git push'": "git pull",
        "timeout 60 git pull && git push": "timeout 60 git pull", "git checkout main && git push": "git checkout",
        "git switch main && git push": "git switch", "git reset --hard origin/main && git push": "git reset",
        "gh repo sync && git push": "gh repo sync", "gh pr merge 1 && git push": "gh pr merge", "gh pr checkout 7 && git tag v1": "gh pr checkout",
        "git cherry-pick -Xrenormalize abc && git push": "git cherry-pick", "git merge --squash other && git commit -m x && git push": "git merge",
        "git cherry-pick -n abc && git commit -m x && git push": "git cherry-pick", "git update-ref refs/heads/x HEAD && git push": "git update-ref",
        "git frobnicate && git push": "git frobnicate", "xargs git pull < refs && git push": "git pull",
        "eval 'git pull && git push'": "eval git pull && git push",
    }

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_push_after_any_git_step_not_known_to_keep_head_asks(self):
        r = self.moved_repo()
        self.assertEqual(gates.check(r.dir), (0, "", ""))
        with mock.patch.object(gates, "check", return_value=(0, "", "")):
            for line, by in self.ASK_LINES.items():
                rc, out, err = self.run_hook(line, r.dir, permission_mode="default")
                self.assertEqual((rc, err), (0, ""), line)
                kind = "tag" if "git tag" in line else "push"
                self.assertEqual(json.loads(out)["hookSpecificOutput"]["permissionDecisionReason"], self.reason(kind, by), line)
                for event in ({"permission_mode": "bypassPermissions"}, {"permission_mode": "dontAsk"}, {}, {"permission_mode": "default", "agent_id": "a1"}):
                    rc, out, err = self.run_hook(line, r.dir, **event)
                    self.assertEqual((rc, out, err.strip()), (2, "", self.reason(kind, by)), (line, event))

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_push_after_git_steps_known_to_keep_head_is_allowed(self):
        r = self.moved_repo()
        for line in ("git status && git push", "git fetch && git push", "git add -A && git commit -m x && git push", "git rebase --abort && git push",
                     "git pull --dry-run && git push", "make test && git push", "git log -1 && git diff && git stash list && git push",
                     "git restore a.txt && git branch -v && git tag v1", "gh pr view 1 && gh pr create -t x && git push", "git merge --quit && git push",
                     "timeout 60 git push", "git cherry-pick -h; git push", "git mv a.txt b.txt && git rm c.txt && git apply p.diff && git push"):
            self.assertEqual(self.run_hook(line, r.dir, permission_mode="bypassPermissions"), (0, "", ""), line)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_the_ask_json_and_the_warnings_share_one_object(self):
        r = self.moved_repo()
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.write("tests/test_run.lua", "x\n")
        r.git("commit", "-q", "-m", "code")  # addon code without a bump: a G2 warning
        self.stamp_for(r, r.git("rev-parse", "HEAD^{tree}").strip())
        rc, out, _ = self.run_hook("git pull && git push", r.dir, permission_mode="default")
        data = json.loads(out)
        self.assertEqual((rc, sorted(data)), (0, ["hookSpecificOutput", "systemMessage"]))
        self.assertEqual(data["hookSpecificOutput"]["permissionDecision"], "ask")

    def test_the_hand_off_to_another_gate_passes_its_json_and_the_event_through(self):
        r = Repo(self)
        ask = {"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask", "permissionDecisionReason": "why"}}
        r.write("tools/gates.py", "import json, sys\n\ndef hook():\n    pass\n\nev = json.load(sys.stdin)\n"
                "print(json.dumps({'hookSpecificOutput': {'hookEventName': 'PreToolUse', 'permissionDecision': 'ask', "
                "'permissionDecisionReason': ev['permission_mode'] + ' ' + str(ev.get('agent_id'))}}))\n")
        rc, out, _ = self.run_hook("git push", r.dir, permission_mode="plan", agent_id="a9")
        self.assertEqual(rc, 0)
        ask["hookSpecificOutput"]["permissionDecisionReason"] = "plan a9"
        self.assertEqual(json.loads(out), ask)

class HookHandoff(HookBase, unittest.TestCase):
    def test_a_repository_with_its_own_gate_is_judged_by_it(self):
        r = Repo(self)
        r.write("tools/gates.py", "import os, sys\n\ndef hook():\n    pass\n\n"
                "sys.stderr.write('own gate ran %s\\n' % os.environ.get('GATES_DELEGATED'))\nsys.exit(int(open(sys.argv[0] + '.rc').read()))\n")
        for rc, want in (("0", 0), ("2", 2), ("1", 2)):
            with open(os.path.join(r.dir, "tools", "gates.py.rc"), "w") as fh:
                fh.write(rc)
            got, _, err = self.run_hook("git status", r.dir)
            self.assertEqual(got, want, rc)
            self.assertIn("own gate ran 1", err)
        with mock.patch.dict(os.environ, {"GATES_DELEGATED": "1"}):
            self.assertEqual(self.run_hook("git status", r.dir), (0, "", ""))  # no second hand-off

    def test_a_command_that_targets_another_gated_repository_is_judged_by_its_gate(self):
        plain = tempfile.mkdtemp()  # the session folder: outside any repository, so the session hand-off does not run
        self.addCleanup(shutil.rmtree, plain, True)
        r = Repo(self)
        r.write("tools/gates.py", "import json, os, sys\n\ndef hook():\n    pass\n\n"
                "only = os.environ.get('GATES_ONLY')\nrc = int(open(sys.argv[0] + '.rc').read())\n"
                "if rc == 2:\n    sys.stderr.write('own gate blocked %s\\n' % only)\n"
                "elif rc == 0:\n    print(json.dumps({'systemMessage': 'Change gate warnings:\\nW ' + only, 'hookSpecificOutput': "
                "{'hookEventName': 'PreToolUse', 'permissionDecision': 'ask', 'permissionDecisionReason': 'A ' + only}}))\n"
                "sys.exit(rc)\n")
        root = gates.toplevel(r.dir)
        command = "cd %s && git push" % shlex.quote(r.dir)
        with open(os.path.join(r.dir, "tools", "gates.py.rc"), "w") as fh:
            fh.write("2")
        rc, _, err = self.run_hook(command, plain)
        self.assertEqual(rc, 2)
        self.assertIn("own gate blocked " + root, err)
        with open(os.path.join(r.dir, "tools", "gates.py.rc"), "w") as fh:
            fh.write("0")
        rc, out, _ = self.run_hook(command, plain, permission_mode="default")
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["systemMessage"], "Change gate warnings:\nW " + root)
        self.assertEqual(data["hookSpecificOutput"]["permissionDecisionReason"], "A " + root)
        with open(os.path.join(r.dir, "tools", "gates.py.rc"), "w") as fh:
            fh.write("1")
        rc, _, err = self.run_hook(command, plain)
        self.assertEqual(rc, 2)
        self.assertIn("ended with exit 1", err)

    def test_two_gated_repositories_in_one_line_are_both_judged_by_their_own_copies(self):
        x, y = Repo(self), Repo(self)
        self.fake_gate(x, 0, self.ASK)
        self.fake_gate(y, 0, self.ASK)
        rx, ry = gates.toplevel(x.dir), gates.toplevel(y.dir)
        rc, out, err = self.run_hook(self.push_in(x, y), self.plain(), permission_mode="default")
        self.assertEqual((rc, err), (0, ""))
        data = json.loads(out)
        self.assertEqual(data["systemMessage"], "Change gate warnings:\nW %s\nW %s" % (rx, ry))
        self.assertEqual(data["hookSpecificOutput"]["permissionDecisionReason"], "A %s. A %s." % (rx, ry))  # one ask, both reasons
        for r, root in ((x, rx), (y, ry)):
            env = self.env_of(r)
            self.assertEqual((env["GATES_ONLY"], env["GATES_DELEGATED"]), (root, "1"))  # judges its repository alone, hands nothing on
            self.assertAlmostEqual(float(env["GATES_DEADLINE"]), time.time() + gates.BUDGET, delta=gates.BUDGET / 2)
        for blocked in (x, y):
            self.respond(blocked, 2, stderr="Change gate blocked push in ROOT:\nSTAMP: no")
            rc, out, err = self.run_hook(self.push_in(x, y), self.plain(), permission_mode="default")
            self.assertEqual((rc, out), (2, ""))
            self.assertIn("Change gate blocked push in %s:" % gates.toplevel(blocked.dir), err)
            self.respond(blocked, 0, self.ASK)

    def test_the_same_block_or_warning_from_two_copies_is_shown_once(self):
        x, y = Repo(self), Repo(self)
        for r in (x, y):  # an older copy that judges the whole line says the same thing as the other
            self.fake_gate(r, 2, stderr="Change gate blocked push in /shared:\nSTAMP: no\nChange gate blocked push in ROOT:\nSTAMP: no")
        rc, _, err = self.run_hook(self.push_in(x, y), self.plain())
        self.assertEqual(rc, 2)
        self.assertEqual(err.count("Change gate blocked push in /shared:"), 1)
        self.assertEqual(err.count("Change gate blocked"), 3)
        for r in (x, y):
            self.respond(r, 0, '{"systemMessage": "Change gate warnings:\\nWARN - G2: same"}')
        rc, out, _ = self.run_hook(self.push_in(x, y), self.plain())
        self.assertEqual((rc, json.loads(out)), (0, {"systemMessage": "Change gate warnings:\nWARN - G2: same"}))

    def test_output_of_another_copy_that_is_not_an_ask_or_a_warning_blocks(self):
        r = Repo(self)
        ask = {"hookEventName": "PreToolUse", "permissionDecision": "ask", "permissionDecisionReason": "why"}
        bad = [{"hookSpecificOutput": dict(ask, permissionDecision="deny")}, {"hookSpecificOutput": dict(ask, permissionDecision="allow")},
               {"decision": "block", "reason": "x"}, {"continue": False}, {"hookSpecificOutput": dict(ask, permissionDecisionReason="")},
               {"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask"}},
               {"hookSpecificOutput": dict(ask, hookEventName="PostToolUse")}, {"hookSpecificOutput": dict(ask, updatedInput={"command": "ls"})},
               {"systemMessage": 5}, {"systemMessage": "w", "suppressOutput": True}, [], "ask"]
        self.fake_gate(r)
        for shape in [json.dumps(b) for b in bad] + ["not json", "{"]:
            self.respond(r, 0, shape)
            rc, out, err = self.run_hook(self.push_in(r), self.plain(), permission_mode="default")
            self.assertEqual((rc, out), (2, ""), shape)
            self.assertIn("gave output this gate does not understand", err, shape)
            self.assertNotIn("ended with exit 0", err, shape)
        for shape in ("", "\n", json.dumps({"hookSpecificOutput": ask}), json.dumps({"systemMessage": "Change gate warnings:\nw"})):
            self.respond(r, 0, shape)
            self.assertEqual(self.run_hook(self.push_in(r), self.plain(), permission_mode="default")[0], 0, shape)

    def test_a_copy_given_gates_only_judges_that_repository_alone_and_hands_nothing_on(self):
        y = Repo(self)  # first: Repo sets GATE_BASE, and x is the repository judged for real
        x = Repo(self)
        self.fake_gate(y, 0)  # y has its own copy and no stamp
        x.write(".gitignore", "build/\n")
        x.commit()
        self.stamp_for(x, x.git("rev-parse", "HEAD^{tree}").strip())
        line = self.push_in(x, y)
        with mock.patch.dict(os.environ, {"GATES_ONLY": gates.toplevel(x.dir), "GATES_DELEGATED": "1"}), \
                mock.patch.object(gates, "judged_by", side_effect=AssertionError("handed on")):
            if shutil.which("conftest"):
                self.assertEqual(self.run_hook(line, self.plain()), (0, "", ""))
            with mock.patch.object(gates, "gate_repo", return_value=([], "")) as judged:
                self.assertEqual(self.run_hook(line, self.plain())[0], 0)
            self.assertEqual([c.args[0] for c in judged.call_args_list], [gates.toplevel(x.dir)])  # y is skipped
        self.assertFalse(os.path.exists(os.path.join(y.dir, "tools", "gates.py.env")))

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_session_handed_to_a_worktree_copy_still_hands_another_repository_to_its_own_copy(self):
        w, a = Repo(self), Repo(self)
        shutil.copy(os.path.join(HERE, "gates.py"), os.path.join(w.dir, "tools", "gates.py"))  # the session's worktree: a real, other copy
        w.commit()
        a.write(".gitignore", "build/\n")
        a.commit()
        self.stamp_for(a, a.git("rev-parse", "HEAD^{tree}").strip())  # the worktree copy alone would let the push through
        self.fake_gate(a, 2, stderr="own gate of a blocked ROOT")
        a.commit()
        self.stamp_for(a, a.git("rev-parse", "HEAD^{tree}").strip())
        rc, _, err = self.run_hook(self.push_in(a), w.dir, permission_mode="default")
        self.assertEqual(rc, 2, err)
        self.assertIn("own gate of a blocked " + gates.toplevel(a.dir), err)
        self.assertEqual(self.env_of(a)["GATES_ONLY"], gates.toplevel(a.dir))
        self.respond(a, 0)
        self.assertEqual(self.run_hook(self.push_in(a), w.dir, permission_mode="default")[0], 0)

    def test_the_hook_blocks_when_its_time_runs_out(self):
        r = Repo(self)
        self.fake_gate(r, 0, sleep=30)
        start = time.time()
        with mock.patch.object(gates, "BUDGET", 2):
            rc, out, err = self.run_hook(self.push_in(r), self.plain(), permission_mode="default")
        self.assertEqual((rc, out), (2, ""))
        self.assertIn("did not end within the time of the hook (2 s)", err)
        self.assertLess(time.time() - start, 20)
        with mock.patch.dict(os.environ, {"GATES_DEADLINE": repr(time.time() - 1)}):  # a copy started with no time left
            rc, _, err = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("did not end within its time", err)

    def test_flags_and_values_are_told_apart(self):
        cases = {
            "git commit -uall -m x": {"commit"},
            "git commit -m '-add x'": {"commit"},
            "git commit -am x": {"commit", "all"},
            "git commit -va -m x": {"commit", "all"},
            "git tag -d v1": set(),
            "git tag -v v1.0": set(),
            "git tag --contains HEAD": set(),
            "git tag v1 -m -l": {"tag"},
        }
        for command, want in cases.items():
            self.assertEqual(gates.git_actions(command), want, command)

    def test_bad_input_blocks_instead_of_crashing(self):
        out, err = io.StringIO(), io.StringIO()
        with mock.patch("sys.stdout", out), mock.patch("sys.stderr", err):
            self.assertEqual(gates.hook(io.StringIO("not json")), 2)
            self.assertEqual(gates.hook(io.StringIO("[]")), 2)
        self.assertIn("could not run", err.getvalue())

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_broken_stamp_blocks_a_push_with_the_stamp_message(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        os.makedirs(os.path.join(r.dir, "build"))
        for text, want in (("[]", "another tree"), ("not json", "no verification stamp"), ('{"tree": 5}', "another tree")):
            with open(os.path.join(r.dir, gates.STAMP), "w") as fh:
                fh.write(text)
            rc, _, err = self.run_hook("git push", r.dir)  # the rules pass: only the stamp blocks
            self.assertEqual(rc, 2, text)
            self.assertIn("STAMP: ", err, text)
            self.assertIn(want, err, text)
            self.assertNotIn("FAIL", err, text)

    def test_a_session_folder_outside_any_repository_has_nothing_to_gate(self):
        plain = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, plain, True)
        for command in ("git push", "git commit -m x", "git tag v1", "timeout 9 git push", "cd %s && git push" % shlex.quote(plain)):
            self.assertEqual(self.run_hook(command, plain), (0, "", ""), command)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_session_outside_a_repository_still_judges_a_step_in_a_gated_repository(self):
        r = Repo(self)
        plain = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, plain, True)
        rc, _, err = self.run_hook("cd %s && git push" % shlex.quote(r.dir), plain)
        self.assertEqual(rc, 2)
        self.assertIn("no verification stamp", err)

    @unittest.skipUnless(shutil.which("sh") and shutil.which("python3"), "sh and python3 are needed")
    def test_the_settings_command_lets_a_missing_script_through_and_blocks_any_failure(self):
        with open(os.path.join(ROOT, ".claude", "settings.json")) as fh:
            command = json.load(fh)["hooks"]["PreToolUse"][0]["hooks"][0]["command"]
        project = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, project, True)

        def run():
            env = dict(os.environ, CLAUDE_PROJECT_DIR=project)
            return subprocess.run(["sh", "-c", command], env=env, input="{}", stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True).returncode

        self.assertEqual(run(), 0)  # no tools/gates.py: the commands go through
        os.makedirs(os.path.join(project, "tools"))
        for code, want in ((0, 0), (1, 2), (2, 2), (3, 2)):
            with open(os.path.join(project, "tools", "gates.py"), "w") as fh:
                fh.write("import sys\nsys.exit(%d)\n" % code)
            self.assertEqual(run(), want, code)
        with open(os.path.join(project, "tools", "gates.py"), "w") as fh:
            fh.write("def broken(:\n")  # a script that fails to start
        self.assertEqual(run(), 2)

class HookPolicy(HookBase, unittest.TestCase):
    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_the_commit_gate_sees_what_the_command_stages(self):
        r = Repo(self)
        r.write("CheckThat/Model/Run.lua", "return 2\n", stage=False)
        for command in ("git add -A && git commit -m x", "git commit -am x", "git commit CheckThat/Model/Run.lua -m x"):
            rc, _, err = self.run_hook(command, r.dir)
            self.assertEqual(rc, 2, command)
            self.assertIn("G6:", err, command)  # code without a test; the missing bump is only a warning
        self.assertEqual(r.git("diff", "--cached", "--name-only"), "")  # the real index is untouched

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_code_lands_before_its_bump_and_a_bump_only_commit_releases_it(self):
        r = Repo(self)
        r.git("tag", "v1.3.0")
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.write("tests/test_run.lua", "x\n")
        rc, out, err = self.run_hook("git commit -m x", r.dir)  # code and a test, no bump: a warning
        self.assertEqual((rc, err), (0, ""))
        self.assertIn("G2:", json.loads(out)["systemMessage"])
        r.commit()
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()  # the code is in the base now
        self.bump(r)
        self.assertEqual(self.run_hook("git commit -m release", r.dir), (0, "", ""))  # the bump only, code since the tag

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_lowered_or_altered_version_is_no_release_even_with_code_since_the_tag(self):
        r = Repo(self)
        r.git("tag", "v1.3.0")
        r.write("CheckThat/Model/Run.lua", "return 2\n")
        r.write("tests/test_run.lua", "x\n")
        r.commit()
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()  # code since the tag, none in this change
        for version in ("1.2.0", "1.3.0-beta"):
            for toc in gates.TOCS:
                r.write(toc, TOC % version)
            r.write("docs/agent-integration.md", "doc: 1\ncheckthat: %s\n" % version)
            self.assertEqual(r.facts()["version"]["raised"], False, version)
            rc, _, err = self.run_hook("git commit -m x", r.dir)
            self.assertEqual(rc, 2, version)
            self.assertIn("G2:", err, version)
            self.assertIn("without rising", err, version)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_bump_with_no_code_since_the_tag_is_blocked(self):
        r = Repo(self)
        r.git("tag", "v1.3.0")
        r.write("tools/ct.py", "x\n")
        r.commit()
        os.environ["GATE_BASE"] = r.git("rev-parse", "HEAD").strip()
        self.bump(r)
        rc, _, err = self.run_hook("git commit -m release", r.dir)
        self.assertEqual(rc, 2)
        self.assertIn("G2:", err)
        self.assertIn("tools-only", err)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_add_commit_and_push_in_one_line_need_a_stamp_for_the_new_tree(self):
        r = Repo(self)
        r.write(".gitignore", "build/\n")
        r.commit()
        r.write("docs/notes.md", "x\n", stage=False)
        self.stamp_for(r, gates.worktree_tree(r.dir))
        self.assertEqual(self.run_hook("git add -A && git commit -m x && git push", r.dir)[0], 0)
        self.assertEqual(self.run_hook("git push && git commit -m x", r.dir)[0], 2)  # the push sends HEAD

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_toc_only_change_without_a_version_change_warns(self):
        r = Repo(self)
        for toc in gates.TOCS:
            r.write(toc, (TOC % "1.3.0").replace("11508", "11509"))
        rc, out, _ = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 0)
        self.assertIn("G2: files under CheckThat/ changed (CheckThat/CheckThat_Camelot.toc, CheckThat/CheckThat_Vanilla.toc)",
                      json.loads(out)["systemMessage"])

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_a_warning_passes_and_is_shown(self):
        r = Repo(self)
        r.write("CHANGELOG.md", CHANGELOG.replace("It works.", "It works well."))
        rc, out, _ = self.run_hook("git commit -m x", r.dir)
        self.assertEqual(rc, 0)
        self.assertIn("G8:", json.loads(out)["systemMessage"])

    def test_v458_dry_run_help_echo_grep_c_and_subshell_pushd(self):
        # dry-run and help do not trigger gated steps
        self.assertEqual(gates.git_steps("git push --dry-run"), [])
        self.assertEqual(gates.git_steps("git push -n"), [])
        self.assertEqual(gates.git_steps("git push --help"), [])
        self.assertEqual(gates.git_steps("git commit --dry-run -m x"), [])
        self.assertEqual(gates.git_steps("git commit -h"), [])
        # echo/printf and grep -c / wc -c do not run git
        self.assertEqual(gates.git_steps("echo git push"), [])
        self.assertEqual(gates.git_steps('printf "%s\\n" git commit'), [])
        self.assertEqual(gates.git_steps('grep -c "git push" notes.txt'), [])
        self.assertEqual(gates.git_steps('wc -c "git push"'), [])
        # pushd inside a subshell does not leak to popd outside it
        steps = gates.git_steps("(pushd /tmp/a && true); popd; git push", cwd="/tmp/root", isdir=lambda _: True)
        self.assertEqual(steps, [("push", None, os.path.abspath("/tmp/root"))])


class MakeVerify(unittest.TestCase):
    """make verify, run for real in a temporary repository: the real recipe from the Makefile, the real tools/gates.py, and
    test and check targets that run test.sh and check.sh (stubs the test writes). It starts make, so --fast skips it."""

    def setUp(self):
        if not shutil.which("make"):
            self.skipTest("make is not installed")
        with open(os.path.join(ROOT, "Makefile")) as fh:
            lines = fh.read().split("\n")
        start = lines.index("verify:")
        end = next(i for i in range(start, len(lines)) if not lines[i].strip())
        self.r = Repo(self)
        shutil.copy(os.path.join(HERE, "gates.py"), os.path.join(self.r.dir, "tools", "gates.py"))
        self.r.write("Makefile", ".PHONY: verify test check\n" + "\n".join(lines[start:end]) + "\ntest:\n\t@sh test.sh\ncheck:\n\t@sh check.sh\n")
        self.r.write(".gitignore", "build/\n")
        self.outside = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.outside, True)
        self.stamp = os.path.join(self.r.dir, gates.STAMP)
        self.stubs("exit 0", "exit 0")

    def stubs(self, test, check):
        self.r.write("test.sh", test + "\n", stage=False)
        self.r.write("check.sh", check + "\n", stage=False)
        self.r.commit()

    def verify(self):
        env = dict(os.environ, OUT=self.outside)
        return subprocess.run(["make", "--no-print-directory", "verify"], cwd=self.r.dir, env=env, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True)

    def old_stamp(self):
        os.makedirs(os.path.dirname(self.stamp), exist_ok=True)
        with open(self.stamp, "w") as fh:
            fh.write("{}\n")

    def test_passing_stubs_write_a_stamp(self):
        p = self.verify()
        self.assertEqual(p.returncode, 0, p.stdout)
        with open(self.stamp) as fh:
            data = json.load(fh)
        self.assertEqual((data["test"], data["check"]), (0, 0))
        self.assertEqual(data["tree"], gates.worktree_tree(self.r.dir))

    def test_an_old_stamp_is_removed_before_the_stubs_run(self):
        self.stubs('[ -e build/verify.json ] && echo present > "$OUT/seen" || echo absent > "$OUT/seen"', "exit 0")
        self.old_stamp()
        self.assertEqual(self.verify().returncode, 0)
        with open(os.path.join(self.outside, "seen")) as fh:
            self.assertEqual(fh.read().strip(), "absent")

    def test_a_failing_test_or_check_leaves_no_stamp_and_fails(self):
        for test, check in (("exit 3", "exit 0"), ("exit 0", "exit 4")):
            with self.subTest(test=test, check=check):
                self.stubs(test, check)
                self.old_stamp()
                p = self.verify()
                self.assertNotEqual(p.returncode, 0, p.stdout)
                self.assertFalse(os.path.exists(self.stamp))

    def test_a_file_changed_by_the_test_leaves_no_stamp(self):
        self.stubs("echo changed > touched.txt", "exit 0")
        p = self.verify()
        self.assertNotEqual(p.returncode, 0, p.stdout)
        self.assertIn("files changed while make verify ran", p.stdout)
        self.assertFalse(os.path.exists(self.stamp))


class GitHooks(unittest.TestCase):
    origin = "https://github.com/NullStatBonus/wow-checkthat.git"

    def feature(self):
        r = Repo(self)
        r.git("remote", "add", "origin", self.origin)
        r.git("update-ref", "refs/remotes/origin/main", "HEAD")
        r.git("checkout", "-qb", "feature/example")
        r.write("Makefile", "build:\n")
        r.write(".github/workflows/ci.yml", "gate: ${{ needs.windows.result }}\n")
        r.commit()
        r.git("update-ref", "refs/remotes/origin/main", "HEAD")
        r.write("tools/x.py", "x = 1\n")
        r.commit()
        sha = r.git("rev-parse", "HEAD").strip()
        line = "refs/heads/feature/example %s refs/heads/feature/example %s" % (sha, "0" * 40)
        return r, line

    def protection(self, r):
        return {"branches/main": {"commit": {"sha": r.git("rev-parse", "origin/main").strip()}},
                "rules/branches/main": [{"type": "pull_request", "ruleset_id": 7},
                                        {"type": "required_status_checks", "ruleset_id": 7}],
                "rulesets/7": {"enforcement": "active", "bypass_actors": [], "rules": [
                    {"type": "pull_request"}, {"type": "required_status_checks", "parameters": {
                        "strict_required_status_checks_policy": True,
                        "required_status_checks": [{"context": "test", "integration_id": 15368}]}}]}}

    @unittest.skipUnless(shutil.which("make") and shutil.which("conftest"), "needs make and conftest")
    def test_only_verified_feature_push_can_defer_full_run(self):
        r, line = self.feature()
        info = self.protection(r)
        with mock.patch.dict(os.environ, {"GATE_BASE": ""}), mock.patch.object(
                gates, "github_read", side_effect=info.__getitem__), mock.patch("sys.stderr", io.StringIO()):
            self.assertEqual(gates.pre_push(r.dir, [line], "origin", self.origin), 0)
            self.assertFalse(os.path.exists(os.path.join(r.dir, gates.STAMP)))
            r.write("openspec/changes/active/proposal.md", "unfinished")
            self.assertNotEqual(gates.pre_push(r.dir, [line], "origin", self.origin), 0)
            r.git("rm", "-qrf", "openspec/changes/active")
            for lines, remote, url in [
                ([line, line], "origin", self.origin), ([line], "elsewhere", self.origin),
                ([line], "origin", self.origin + ".other"), ([line.replace("feature/example", "main")], "origin", self.origin),
                ([line.replace("feature/example", "release/2")], "origin", self.origin),
                ([line.replace("heads/feature/example", "tags/v1")], "origin", self.origin),
                ([line.replace("feature/example", "feature/other", 1)], "origin", self.origin),
                (["bad ref"], "origin", self.origin)]:
                with self.subTest(lines=lines, remote=remote, url=url):
                    self.assertNotEqual(gates.pre_push(r.dir, lines, remote, url), 0)
            info["branches/main"]["commit"]["sha"] = "0" * 40
            self.assertNotEqual(gates.pre_push(r.dir, [line], "origin", self.origin), 0)
            info.clear()
            info.update(self.protection(r))
            old = line.split()[1]
            r.write(".github/workflows/ci.yml", "changed")
            r.commit()
            self.assertNotEqual(gates.pre_push(r.dir, [line], "origin", self.origin), 0)
            line = line.replace(old, r.git("rev-parse", "HEAD").strip())
            self.assertNotEqual(gates.pre_push(r.dir, [line], "origin", self.origin), 0)

    def test_feature_protection_rejects_weak_missing_or_ambiguous_rules(self):
        r, _ = self.feature()
        base = r.git("rev-parse", "origin/main").strip()
        for fault in ("bypass", "disabled", "no-pr", "no-check", "stale", "wrong-app", "wrong-name",
                      "unrelated", "unknown", "timeout"):
            info = self.protection(r)
            rule = info["rulesets/7"]
            params = rule["rules"][1]["parameters"]
            if fault == "bypass":
                rule["bypass_actors"].append({"actor_type": "RepositoryRole"})
            elif fault == "disabled":
                rule["enforcement"] = "evaluate"
            elif fault == "no-pr":
                rule["rules"].pop(0)
            elif fault == "no-check":
                params["required_status_checks"] = []
            elif fault == "stale":
                params["strict_required_status_checks_policy"] = False
            elif fault == "wrong-app":
                params["required_status_checks"][0].pop("integration_id")
            elif fault == "wrong-name":
                params["required_status_checks"][0]["context"] = "different"
            elif fault == "unrelated":
                info["rules/branches/main"].pop()
            elif fault == "unknown":
                rule.pop("bypass_actors")
            side_effect = subprocess.TimeoutExpired("gh", 6) if fault == "timeout" else info.__getitem__
            with self.subTest(fault=fault), mock.patch.object(gates, "github_read", side_effect=side_effect):
                self.assertFalse(gates.protected_main(base))

    def pre_push(self, r, lines):
        err = io.StringIO()
        with mock.patch("sys.stderr", err):
            rc = gates.pre_push(r.dir, lines)
        return rc, err.getvalue()

    def test_a_deleted_ref_sends_nothing_to_judge(self):
        r = Repo(self)
        self.assertEqual(self.pre_push(r, ["(delete) %s refs/heads/x %s" % ("0" * 40, "1" * 40)]), (0, ""))

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_pre_push_needs_a_stamp_for_the_tree_of_each_ref_it_sends(self):
        r = Repo(self)
        r.write("tools/x.py", "x = 1\n")
        r.commit()
        sha = r.git("rev-parse", "HEAD").strip()
        r.write("tools/x.py", "x = 2\n")  # staged, not pushed: the push is judged on the commit
        line = "refs/heads/x %s refs/heads/x %s" % (sha, "0" * 40)
        rc, err = self.pre_push(r, [line])
        self.assertEqual(rc, 1)
        self.assertIn("Change gate blocked the push of refs/heads/x:", err)
        self.assertIn("STAMP: no verification stamp", err)
        gates.write_json(os.path.join(r.dir, gates.STAMP), {"tree": r.git("rev-parse", "HEAD^{tree}").strip()})
        self.assertEqual(self.pre_push(r, [line]), (0, ""))
        self.assertEqual(os.environ.get("GIT_INDEX_FILE"), None, "the index is put back")

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_each_ref_is_judged_on_its_own_tree_and_the_base_is_put_back(self):
        r = Repo(self)
        r.write("tools/x.py", "x = 1\n")
        r.commit()
        old = r.git("rev-parse", "HEAD").strip()
        r.git("tag", "-a", "v9", "-m", "v9")
        r.write("tools/x.py", "x = 2\n")
        r.commit()
        new = r.git("rev-parse", "HEAD").strip()
        tag = r.git("rev-parse", "v9").strip()
        gates.write_json(os.path.join(r.dir, gates.STAMP), {"tree": r.git("rev-parse", "HEAD^{tree}").strip()})
        base = os.environ["GATE_BASE"]
        rc, err = self.pre_push(r, ["refs/heads/x %s refs/heads/x %s" % (new, "0" * 40), "refs/tags/v9 %s refs/tags/v9 %s" % (tag, "0" * 40)])
        self.assertEqual(rc, 1)
        self.assertNotIn("push of refs/heads/x", err)
        self.assertIn("Change gate blocked the push of refs/tags/v9:", err, "a tag is judged on the tree of its commit, %s" % old)
        self.assertEqual(os.environ["GATE_BASE"], base, "the base is put back")

    def test_a_push_with_no_base_cannot_run(self):
        r = Repo(self)
        sha = r.git("rev-parse", "HEAD").strip()
        err = io.StringIO()
        with mock.patch.dict(os.environ, {"GATE_BASE": ""}), mock.patch("sys.stdin", io.StringIO("refs/heads/x %s refs/heads/x %s\n" % (sha, "0" * 40))), \
                mock.patch("sys.stderr", err), mock.patch("os.getcwd", return_value=r.dir):
            self.assertEqual(gates.main(["pre-push"]), 2)
        self.assertIn("merge-base", err.getvalue())

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_the_pre_push_hook_refuses_a_push_without_a_stamp(self):
        r = Repo(self)
        shutil.copy(os.path.join(ROOT, "tools", "gates.py"), os.path.join(r.dir, "tools", "gates.py"))
        shutil.copytree(os.path.join(ROOT, ".githooks"), os.path.join(r.dir, ".githooks"))
        r.commit()
        r.git("config", "core.hooksPath", ".githooks")
        remote = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, remote, True)
        subprocess.run(["git", "init", "-q", "--bare", remote], check=True)
        push = ["git", "-C", r.dir, "push", "-q", remote, "HEAD:refs/heads/x"]
        p = subprocess.run(push, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("STAMP: no verification stamp", p.stdout)
        gates.write_json(os.path.join(r.dir, gates.STAMP), {"tree": r.git("rev-parse", "HEAD^{tree}").strip()})
        p = subprocess.run(push, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertEqual(p.returncode, 0, p.stdout)

    @unittest.skipUnless(shutil.which("conftest"), "conftest is not installed")
    def test_the_git_hooks_run_the_gate(self):
        r = Repo(self)
        shutil.copy(os.path.join(ROOT, "tools", "gates.py"), os.path.join(r.dir, "tools", "gates.py"))
        shutil.copytree(os.path.join(ROOT, ".githooks"), os.path.join(r.dir, ".githooks"))
        r.git("config", "core.hooksPath", ".githooks")
        r.write("openspec/changes/add-thing/proposal.md", "x\n")
        p = subprocess.run(["git", "-C", r.dir, "commit", "-q", "-m", "x"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("G1: OpenSpec change 'add-thing' is still active", p.stdout)
        r.git("rm", "-q", "-r", "-f", "openspec/changes/add-thing")
        r.write("tools/x.py", "x = 1\n")
        p = subprocess.run(["git", "-C", r.dir, "commit", "-q", "-m", "x"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.assertEqual(p.returncode, 0, p.stdout)


if __name__ == "__main__":
    unittest.main()
