# Change gates: the AGENTS.md process rules, checked against the facts tools/gates.py writes (build/gate-facts.json).
# deny blocks a commit, push, tag or pull request; warn only reports. Each message starts with its rule ID.
# Run with: make gates. Tests: conftest verify --policy policy
package main

import rego.v1

tocs := {"CheckThat/CheckThat_Vanilla.toc", "CheckThat/CheckThat_Camelot.toc"}

addon_changed := [p | some p in input.changed; startswith(p, "CheckThat/")]

addon_beyond_toc := [p | some p in addon_changed; not p in tocs]

logic_changed := [p |
	some p in addon_changed
	not startswith(p, "CheckThat/Libs/")
	regex.match(`\.(lua|xml)$`, p)
]

# Only an added or modified test file counts: a deletion or a fixture does not.
counted_file_patterns := [
	`^tests/test_[^/]*\.lua$`,
	`^tests/[^/]*helpers[^/]*\.lua$`,
	`^tests/replay/[^/]*\.lua$`,
	`^tools/test_[^/]*\.py$`,
	`^plans/selftest\.yaml$`,
]

has_test_change if {
	some p in input.added_or_modified
	some pattern in counted_file_patterns
	regex.match(pattern, p)
}

changed(path) if path in input.changed

changed_under(dir) if {
	some p in input.changed
	startswith(p, dir)
}

# G11: never let a release or a change to the checks authorize its own lighter push.
requires_stamp(p) if p in tocs
requires_stamp(p) if p in {"Makefile", "CHANGELOG.md", "tools/gates.py"}
requires_stamp(p) if regex.match(`^(\.github/|\.githooks/|policy/)`, p)

deny contains msg if {
	input.defer_full_run == true
	some p in input.changed
	requires_stamp(p)
	msg := sprintf("G11: %s changes release or verification inputs. Run make verify.", [p])
}

# G0: the facts have the shape the rules read, so a missing key blocks instead of passing every rule
fact_types := {
	["active_changes"]: "array", ["addon_since_tag"]: "array", ["changed"]: "array", ["added_or_modified"]: "array", ["toc"]: "object", ["schemas"]: "array",
	["version", "base"]: "string", ["version", "head"]: "string", ["version", "changed"]: "boolean",
	["version", "raised"]: "boolean", ["version", "major_raised"]: "boolean",
	["changelog", "edited"]: "boolean", ["changelog", "new_headings"]: "array", ["changelog", "entries"]: "array",
	["changelog", "other"]: "array", ["changelog", "empty_sections"]: "array",
	["changelog", "top_version"]: "string", ["contract_version"]: "string", ["deferrals"]: "array",
	["contract_doc", "base"]: "number", ["contract_doc", "head"]: "number",
	["toc", "CheckThat/CheckThat_Vanilla.toc"]: "string", ["toc", "CheckThat/CheckThat_Camelot.toc"]: "string",
}

deny contains msg if {
	some path, t in fact_types
	type_name(object.get(input, path, null)) != t
	msg := sprintf("G0: the gate facts have no %s %s. Fix tools/gates.py facts.", [t, concat(".", path)])
}

# last_tag is a tag name, or null when the repository has no release tag
deny contains msg if {
	not type_name(object.get(input, "last_tag", 0)) in {"string", "null"}
	msg := "G0: the gate facts have no string or null last_tag. Fix tools/gates.py facts."
}

# tag_version is the TOC version at last_tag, or null when there is no tag or the tag has no version line
deny contains msg if {
	not type_name(object.get(input, "tag_version", 0)) in {"string", "null"}
	msg := "G0: the gate facts have no string or null tag_version. Fix tools/gates.py facts."
}

# G0, the elements: a missing key or a wrong type inside an array makes a built-in error, which leaves a rule undefined, so it
# passes. Each element the rules read is an object with the keys they read, or a string.
items(path) := v if {
	v := object.get(input, path, null)
	is_array(v)
} else := []

string_lists := [["active_changes"], ["addon_since_tag"], ["changed"], ["added_or_modified"], ["changelog", "new_headings"], ["changelog", "empty_sections"]]

object_lists := [["schemas"], ["changelog", "entries"], ["changelog", "other"], ["deferrals"]]

element_keys := [
	[["schemas"], "file", "string"], [["schemas"], "kind", "string"], [["schemas"], "pointer", "string"],
	[["changelog", "entries"], "text", "string"], [["changelog", "entries"], "sentences", "array"],
	[["changelog", "other"], "text", "string"], [["changelog", "other"], "section", "string"],
	[["deferrals"], "file", "string"], [["deferrals"], "line", "number"], [["deferrals"], "kind", "string"], [["deferrals"], "text", "string"],
]

deny contains msg if {
	some path in string_lists
	some i, x in items(path)
	type_name(x) != "string"
	msg := sprintf("G0: %s[%d] is not a string. Fix tools/gates.py facts.", [concat(".", path), i])
}

deny contains msg if {
	some path in object_lists
	some i, x in items(path)
	not is_object(x)
	msg := sprintf("G0: %s[%d] is not an object. Fix tools/gates.py facts.", [concat(".", path), i])
}

deny contains msg if {
	some spec in element_keys
	some i, x in items(spec[0])
	is_object(x)
	type_name(object.get(x, spec[1], null)) != spec[2]
	msg := sprintf("G0: %s[%d] has no %s %s. Fix tools/gates.py facts.", [concat(".", spec[0]), i, spec[2], spec[1]])
}

sentence_list(e) := v if {
	v := object.get(e, "sentences", null)
	is_array(v)
} else := []

deny contains msg if {
	some i, e in items(["changelog", "entries"])
	is_object(e)
	some j, s in sentence_list(e)
	not is_object(s)
	msg := sprintf("G0: changelog.entries[%d].sentences[%d] is not an object. Fix tools/gates.py facts.", [i, j])
}

deny contains msg if {
	some i, e in items(["changelog", "entries"])
	is_object(e)
	some j, s in sentence_list(e)
	is_object(s)
	some key, t in {"words": "number", "start": "string"}
	type_name(object.get(s, key, null)) != t
	msg := sprintf("G0: changelog.entries[%d].sentences[%d] has no %s %s. Fix tools/gates.py facts.", [i, j, t, key])
}

# G1: no active OpenSpec change at commit
deny contains msg if {
	some name in input.active_changes
	msg := sprintf("G1: OpenSpec change '%s' is still active. Archive it (/opsx:archive) before you commit, push or tag.", [name])
}

# G2: the version changes with addon code, and only with it. A bump may wait: code lands first (a warning), and a later
# commit raises the version with no other addon change while addon_since_tag holds the code since the last release tag.
# The files to warn about: every file under CheckThat/ (a TOC file too, as for a new Interface line) when the version did not
# change, and the files beyond the TOC files when it changed without rising (a revert of an unreleased bump).
unbumped := addon_changed if not input.version.changed

unbumped := addon_beyond_toc if {
	input.version.changed
	not input.version.raised
}

warn contains msg if {
	count(unbumped) > 0
	msg := sprintf("G2: files under CheckThat/ changed (%s) but the version in CheckThat/CheckThat_Vanilla.toc and CheckThat/CheckThat_Camelot.toc did not rise from %s. Raise it in this change or in the release commit.", [concat(", ", unbumped), input.version.base])
}

deny contains msg if {
	input.version.raised
	count(addon_beyond_toc) == 0
	count(input.addon_since_tag) == 0
	msg := sprintf("G2: the TOC version changed (%s to %s) but no addon code under CheckThat/ changed in this change or since the last release tag (%v). The version stays for a tools-only change.", [input.version.base, input.version.head, input.last_tag])
}

valid_rise if {
	semver.is_valid(input.version.base)
	semver.is_valid(input.version.head)
	semver.compare(input.version.head, input.version.base) > 0
}

deny contains msg if {
	input.version.raised
	not valid_rise
	msg := sprintf("G2: expected a higher semantic version than %v, got %v.", [input.version.base, input.version.head])
}

# A released version never goes back: CurseForge and Wago need rising versions. A version that does not rise passes only when
# it goes down to a version from the one at the last release tag up to below the base (semver order), which is how unreleased
# bumps are reverted: with v1.3.0 tagged and untagged bumps to 1.3.1 and 1.4.0, 1.4.0 may go back to 1.3.1 or 1.3.0.
tag_version := object.get(input, "tag_version", null)

not_rising if {
	input.version.changed
	not input.version.raised
	input.version.head != input.version.base
}

revert_ok if {
	semver.is_valid(tag_version)
	semver.is_valid(input.version.head)
	semver.is_valid(input.version.base)
	semver.compare(tag_version, input.version.head) <= 0
	semver.compare(input.version.head, input.version.base) < 0
}

deny contains msg if {
	not_rising
	not revert_ok
	msg := sprintf("G2: the TOC version changed (%s to %s) without rising. A version may go down only to undo an unreleased bump: to a version below %s and not below the last released version (%s). To undo a released version, publish a new, higher one.", [input.version.base, input.version.head, input.version.base, released_text])
}

released_text := tag_version if is_string(tag_version)

released_text := sprintf("the last release tag (%s) has no version line in CheckThat/CheckThat_Vanilla.toc", [input.last_tag]) if {
	not is_string(tag_version)
	is_string(input.last_tag)
}

released_text := "there is no release tag" if {
	not is_string(tag_version)
	not is_string(input.last_tag)
}

# A reverted bump takes its changelog section and contract version with it.
above_head(v) if not semver.is_valid(v)

above_head(v) if {
	semver.is_valid(v)
	semver.is_valid(input.version.head)
	semver.compare(v, input.version.head) > 0
}

deny contains msg if {
	not_rising
	above_head(input.changelog.top_version)
	msg := sprintf("G2: the TOC version goes back to %s but the top CHANGELOG.md section is ## %v. Remove the sections above %s.", [input.version.head, input.changelog.top_version, input.version.head])
}

deny contains msg if {
	not_rising
	above_head(input.contract_version)
	msg := sprintf("G2: the TOC version goes back to %s but docs/agent-integration.md says checkthat: %v. Set it to %s.", [input.version.head, input.contract_version, input.version.head])
}

deny contains msg if {
	some path, v in input.toc
	v != input.version.head
	msg := sprintf("G2: %s says version %v but CheckThat/CheckThat_Vanilla.toc says %v. Both TOC files carry the same version.", [path, v, input.version.head])
}

# G3: the changelog follows the version
deny contains msg if {
	input.version.raised
	input.changelog.top_version != input.version.head
	msg := sprintf("G3: the version rose to %s but the top CHANGELOG.md section is ## %v. Add a ## %s section.", [input.version.head, input.changelog.top_version, input.version.head])
}

deny contains msg if {
	count(input.changelog.new_headings) > 0
	not input.version.raised
	msg := sprintf("G3: CHANGELOG.md gained ## %s but the TOC version did not rise. Add a section only with a version bump.", [concat(", ## ", input.changelog.new_headings)])
}

# G4: new changelog entries keep the house format
rank := {"New": 1, "Changed": 2, "Fixed": 3, "Removed": 4}

deny contains msg if {
	some e in input.changelog.entries
	not rank[object.get(e, "prefix", null)]
	msg := sprintf("G4: CHANGELOG.md entry '%s' does not start with '- New:', '- Changed:', '- Fixed:' or '- Removed:'.", [e.text])
}

deny contains msg if {
	some i, e in input.changelog.entries
	i > 0
	prev := input.changelog.entries[i - 1]
	object.get(e, "section", null) == object.get(prev, "section", null)
	rank[object.get(e, "prefix", null)] < rank[object.get(prev, "prefix", null)]
	msg := sprintf("G4: CHANGELOG.md entry '%s' comes after a %s: entry. Order entries New, Changed, Fixed, Removed.", [e.text, prev.prefix])
}

deny contains msg if {
	some o in input.changelog.other
	msg := sprintf("G4: CHANGELOG.md line '%s' in ## %s is not an entry. Write each entry as one '- New:', '- Changed:', '- Fixed:' or '- Removed:' bullet line.", [o.text, o.section])
}

deny contains msg if {
	some h in input.changelog.empty_sections
	msg := sprintf("G4: CHANGELOG.md section ## %s has no entry.", [h])
}

deny contains msg if {
	some e in input.changelog.entries
	some s in e.sentences
	s.words > 20
	msg := sprintf("G4: CHANGELOG.md sentence '%s ...' has %d words. Keep each sentence to 20 words or fewer.", [s.start, s.words])
}

# G5: the integration contract names the released version
deny contains msg if {
	input.version.raised
	input.contract_version != input.version.head
	msg := sprintf("G5: the version rose to %s but docs/agent-integration.md says checkthat: %v. Set it to %s.", [input.version.head, input.contract_version, input.version.head])
}

deny contains msg if {
	base := input.contract_doc.base
	head := input.contract_doc.head
	is_number(base)
	is_number(head)
	not head in {base, base + 1}
	msg := sprintf("G5: docs/agent-integration.md went from doc %v to %v. Keep doc %v or combine the PR's rule changes in doc %v.", [base, head, base, base + 1])
}

# G6: addon logic changes come with a test change
deny contains msg if {
	count(logic_changed) > 0
	not has_test_change
	msg := sprintf("G6: addon code changed (%s) but no test was added or modified (tests/test_*.lua, tests/*helpers*.lua, tests/replay/*.lua, tools/test_*.py or plans/selftest.yaml).", [concat(", ", logic_changed)])
}

# G7: versioned schemas change only by addition
major_rise if {
	input.version.major_raised
	input.version.raised
	valid_rise
	to_number(split(input.version.head, ".")[0]) > to_number(split(input.version.base, ".")[0])
}

deny contains msg if {
	some c in input.schemas
	not major_rise
	msg := sprintf("G7: %s: %s %s. Schemas change only by addition unless the major version rises.", [c.file, c.kind, c.pointer])
}

# G8: an edit to a released changelog section is reported
warn contains msg if {
	input.changelog.edited
	count(input.changelog.new_headings) == 0
	not input.version.raised
	msg := "G8: CHANGELOG.md changed without a version bump. Correct a released entry only on purpose."
}

# G9: docs follow commands and settings
warn contains msg if {
	changed("CheckThat/Core/Slash.lua")
	not changed("docs/commands.md")
	msg := "G9: CheckThat/Core/Slash.lua changed but docs/commands.md did not."
}

warn contains msg if {
	some p in ["CheckThat/Core/Defaults.lua", "CheckThat/Options/"]
	changed_under(p)
	not changed("docs/settings.md")
	msg := sprintf("G9: %s changed but docs/settings.md did not.", [p])
}

# G10: each deferral in an archived design.md names its issue (AGENTS.md, Backlog)
warn contains msg if {
	some d in input.deferrals
	d.kind == "unopened"
	msg := sprintf("G10: %s:%d says an issue is still to open: %s. Open it (gh issue create) and name it as #<number>.", [d.file, d.line, d.text])
}

warn contains msg if {
	some d in input.deferrals
	d.kind == "no issue"
	msg := sprintf("G10: %s:%d is a Non-Goals line with no issue: %s. Name the issue that tracks it as #<number>.", [d.file, d.line, d.text])
}
