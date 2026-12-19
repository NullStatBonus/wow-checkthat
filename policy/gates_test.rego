package main

import rego.v1

test_deferred_verification_keeps_release_and_gate_changes_local if {
    every path in ["CheckThat/CheckThat_Camelot.toc", ".github/workflows/ci.yml", ".githooks/pre-push", "tools/gates.py", "Makefile", "policy/gates.rego", "CHANGELOG.md"] {
        data_in := object.union(clean, {"changed": [path], "defer_full_run": true})
        msgs := deny with input as data_in
        some msg in msgs
        startswith(msg, "G11:")
    }
}

test_deferred_verification_keeps_ordinary_rules if {
    data_in := object.union(clean, {"defer_full_run": true})
    count(deny) == 0 with input as data_in
    active := object.union(data_in, {"active_changes": ["still-open"]})
    msgs := deny with input as active
    some msg in msgs
    startswith(msg, "G1:")
}

# A clean tools-only change: no rule fires.
clean := {
	"contract_doc": {"base": 8, "head": 8},
	"last_tag": "v1.3.0",
	"tag_version": "1.3.0",
	"addon_since_tag": [],
	"active_changes": [],
	"changed": ["tools/ct.py"],
	"added_or_modified": ["tools/ct.py"],
	"toc": {"CheckThat/CheckThat_Vanilla.toc": "1.3.0", "CheckThat/CheckThat_Camelot.toc": "1.3.0"},
	"version": {"base": "1.3.0", "head": "1.3.0", "changed": false, "raised": false, "major_raised": false},
	"contract_version": "1.3.0",
	"changelog": {"edited": false, "top_version": "1.3.0", "new_headings": [], "entries": [], "other": [], "empty_sections": []},
	"schemas": [],
	"deferrals": [],
}

both_tocs(v) := {"CheckThat/CheckThat_Vanilla.toc": v, "CheckThat/CheckThat_Camelot.toc": v}

# A release: addon code, a test, bump, changelog section and contract.
release := object.union(clean, {
	"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "CheckThat/Model/Run.lua", "docs/agent-integration.md", "tests/test_run.lua"],
	"added_or_modified": ["CheckThat/Model/Run.lua", "tests/test_run.lua"],
	"toc": both_tocs("1.4.0"),
	"version": {"base": "1.3.0", "head": "1.4.0", "changed": true, "raised": true, "major_raised": false},
	"contract_version": "1.4.0",
	"changelog": {"edited": true, "top_version": "1.4.0", "new_headings": ["1.4.0"], "entries": [
		{"text": "- New: **A thing.**", "prefix": "New", "sentences": [{"words": 3, "start": "A thing."}]},
		{"text": "- Fixed: **Other.**", "prefix": "Fixed", "sentences": [{"words": 1, "start": "Other."}]},
	], "other": [], "empty_sections": []},
})

has(set, prefix) if {
	some m in set
	startswith(m, prefix)
}

test_clean_passes if {
	count(deny) == 0 with input as clean
	count(warn) == 0 with input as clean
}

test_release_passes if {
	count(deny) == 0 with input as release
	count(warn) == 0 with input as release
}

# G0
test_g0_missing_facts_block if {
	msgs := deny with input as {}
	has(msgs, "G0:")
	count(msgs) == count(fact_types) + 2  # and last_tag and tag_version
}

test_g0_last_tag_is_a_string_or_null if {
	count(deny) == 0 with input as object.union(clean, {"last_tag": null})
	msgs := deny with input as object.remove(clean, ["last_tag"])
	has(msgs, "G0:")
	count(msgs) == 1
	msgs2 := deny with input as object.union(clean, {"last_tag": 5})
	count(msgs2) == 1
}

test_g0_tag_version_is_a_string_or_null if {
	count(deny) == 0 with input as object.union(clean, {"tag_version": null})
	msgs := deny with input as object.remove(clean, ["tag_version"])
	has(msgs, "G0:")
	count(msgs) == 1
	msgs5 := deny with input as object.union(clean, {"tag_version": 5})
	count(msgs5) == 1
}

# G0, the elements
bad_elements(patch) := object.union(clean, patch)

g0_msgs(patch) := msgs if {
	msgs := {m | some m in deny with input as bad_elements(patch); startswith(m, "G0:")}
}

has_text(msgs, text) if {
	some m in msgs
	contains(m, text)
}

test_g0_schema_element_without_keys_blocks if {
	msgs := g0_msgs({"schemas": [{}]})
	has_text(msgs, "string file")
	has_text(msgs, "string kind")
	has_text(msgs, "string pointer")
	count(msgs) == 3
}

test_g0_schema_element_that_is_not_an_object_blocks if {
	msgs := g0_msgs({"schemas": ["x"]})
	has_text(msgs, "schemas[0] is not an object")
	count(msgs) == 1
}

test_g0_schema_element_with_a_wrong_type_blocks if {
	msgs := g0_msgs({"schemas": [{"file": "f", "kind": 1, "pointer": "/p"}]})
	has_text(msgs, "string kind")
	count(msgs) == 1
}

test_g0_entry_without_text_blocks if {
	msgs := g0_msgs({"changelog": object.union(clean.changelog, {"entries": [{"prefix": "New", "sentences": []}]})})
	has_text(msgs, "entries[0] has no string text")
	count(msgs) == 1
}

test_g0_entry_that_is_not_an_object_blocks if {
	msgs := g0_msgs({"changelog": object.union(clean.changelog, {"entries": ["- New: x"]})})
	has_text(msgs, "entries[0] is not an object")
	count(msgs) == 1
}

test_g0_entry_without_sentences_blocks if {
	msgs := g0_msgs({"changelog": object.union(clean.changelog, {"entries": [{"text": "- New: x", "prefix": "New"}]})})
	has_text(msgs, "entries[0] has no array sentences")
	count(msgs) == 1
}

test_g0_sentence_without_start_blocks if {
	e := {"text": "- New: x", "prefix": "New", "sentences": [{"words": 3}]}
	msgs := g0_msgs({"changelog": object.union(clean.changelog, {"entries": [e]})})
	has_text(msgs, "sentences[0] has no string start")
	count(msgs) == 1
}

test_g0_sentence_without_words_or_not_an_object_blocks if {
	e := {"text": "- New: x", "prefix": "New", "sentences": [{"start": "x", "words": "3"}, "x"]}
	msgs := g0_msgs({"changelog": object.union(clean.changelog, {"entries": [e]})})
	has_text(msgs, "sentences[0] has no number words")
	has_text(msgs, "sentences[1] is not an object")
	count(msgs) == 2
}

test_g0_other_line_without_section_blocks if {
	msgs := g0_msgs({"changelog": object.union(clean.changelog, {"other": [{"text": "x"}, 5]})})
	has_text(msgs, "other[0] has no string section")
	has_text(msgs, "other[1] is not an object")
	count(msgs) == 2
}

test_g0_lists_of_strings_block_other_items if {
	msgs := g0_msgs({"changed": ["tools/ct.py", 5], "added_or_modified": [null], "active_changes": [{}], "addon_since_tag": [7]})
	has_text(msgs, "addon_since_tag[0] is not a string")
	has_text(msgs, "changed[1] is not a string")
	has_text(msgs, "added_or_modified[0] is not a string")
	has_text(msgs, "active_changes[0] is not a string")
	count(msgs) == 4
	h := g0_msgs({"changelog": object.union(clean.changelog, {"new_headings": [1], "empty_sections": [false]})})
	has_text(h, "changelog.new_headings[0] is not a string")
	has_text(h, "changelog.empty_sections[0] is not a string")
}

test_g0_wellformed_elements_pass if {
	count(g0_msgs(release)) == 0
	count(g0_msgs({"schemas": [{"file": "f", "kind": "removed", "pointer": ""}]})) == 0
}

test_g0_empty_version_blocks if {
	msgs := deny with input as object.union(object.remove(clean, ["version"]), {"version": {}})
	some m in msgs
	contains(m, "boolean version.raised")
}

test_g0_wrong_flag_type_blocks if {
	v := object.union(clean.version, {"major_raised": "yes"})
	msgs := deny with input as object.union(clean, {"version": v})
	some m in msgs
	contains(m, "boolean version.major_raised")
}

test_g0_wrong_type_blocks if {
	msgs := deny with input as object.union(clean, {"changed": "tools/ct.py"})
	some m in msgs
	contains(m, "array changed")
}

test_g0_null_versions_block if {
	cl := object.union(release.changelog, {"top_version": null})
	msgs := deny with input as object.union(release, {"changelog": cl, "contract_version": null})
	some m in msgs
	contains(m, "string changelog.top_version")
	some n in msgs
	contains(n, "string contract_version")
}

test_g0_empty_toc_blocks if {
	msgs := deny with input as object.union(object.remove(release, ["toc"]), {"toc": {}})
	some m in msgs
	contains(m, "string toc.CheckThat/CheckThat_Vanilla.toc")
}

test_g0_changelog_without_other_or_empty_sections_blocks if {
	msgs := deny with input as object.union(object.remove(release, ["changelog"]), {"changelog": object.remove(release.changelog, ["other", "empty_sections"])})
	some m in msgs
	contains(m, "array changelog.other")
	some n in msgs
	contains(n, "array changelog.empty_sections")
}

test_g4_entry_without_prefix_key if {
	cl := object.union(release.changelog, {"entries": [{"text": "- x", "sentences": []}]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	has(msgs, "G4:")
}

# G1
test_g1_active_change_blocks if {
	msgs := deny with input as object.union(clean, {"active_changes": ["add-thing"]})
	some m in msgs
	startswith(m, "G1:")
	contains(m, "add-thing")
	contains(m, "/opsx:archive")
}

# G2
code_only := object.union(clean, {"changed": ["CheckThat/Model/Run.lua", "tests/test_run.lua"], "added_or_modified": ["CheckThat/Model/Run.lua", "tests/test_run.lua"]})

test_g2_addon_code_without_bump_warns_and_does_not_deny if {
	msgs := warn with input as code_only
	some m in msgs
	startswith(m, "G2:")
	contains(m, "CheckThat/CheckThat_Vanilla.toc")
	contains(m, "CheckThat/Model/Run.lua")
	count(deny) == 0 with input as code_only
}

tools_only_bump := object.union(release, {
	"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "docs/agent-integration.md", "tools/ct.py"],
	"added_or_modified": ["tools/ct.py"],
})

test_g2_tools_only_bump if {
	msgs := deny with input as tools_only_bump
	some m in msgs
	startswith(m, "G2:")
	contains(m, "tools-only")
	contains(m, "v1.3.0")
}

test_g2_tools_only_bump_without_any_tag if {
	msgs := deny with input as object.union(tools_only_bump, {"last_tag": null})
	some m in msgs
	startswith(m, "G2:")
	contains(m, "tools-only")
}

test_g2_toc_only_bump_with_nothing_since_the_tag if {
	msgs := deny with input as object.union(tools_only_bump, {"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "docs/agent-integration.md"]})
	some m in msgs
	contains(m, "tools-only")
}

# A bump-only release: the code landed after the last tag, and this commit raises the version.
bump_only_release := object.union(release, {
	"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "docs/agent-integration.md"],
	"added_or_modified": [],
	"addon_since_tag": ["CheckThat/Model/Run.lua", "CheckThat/UI/Home.lua"],
})

test_g2_bump_only_release_after_code_since_the_tag_passes if {
	count(deny) == 0 with input as bump_only_release
	count(warn) == 0 with input as bump_only_release
}

# A version that is lowered or altered is allowed only back to the version at the last release tag, with or without addon code.
lowered(base, head, extra) := object.union(extra, {"toc": both_tocs(head), "version": {"base": base, "head": head, "changed": true, "raised": false, "major_raised": false}, "contract_version": head})

g2_msgs(inp) := {m | some m in deny with input as inp; startswith(m, "G2:")}

test_g2_a_revert_to_the_released_version_passes_with_and_without_addon_code if {
	# an unreleased 1.4.0 bump is reverted to the 1.3.0 of the last tag
	without_code := lowered("1.4.0", "1.3.0", clean)
	count(deny) == 0 with input as without_code
	with_code := lowered("1.4.0", "1.3.0", object.union(clean, {"changed": ["CheckThat/Model/Run.lua", "tests/test_run.lua"], "added_or_modified": ["tests/test_run.lua", "CheckThat/Model/Run.lua"]}))
	count(deny) == 0 with input as with_code
	since_tag := lowered("1.4.0", "1.3.0", object.union(clean, {"addon_since_tag": ["CheckThat/Model/Run.lua"]}))
	count(deny) == 0 with input as since_tag
}

g2_back_msgs(inp) := {m | some m in g2_msgs(inp); contains(m, "without rising")}

test_g2_a_version_other_than_the_released_one_is_denied_with_or_without_addon_code if {
	every head in ["1.2.0", "1.3.0-beta", "1.2.9"] {
		with_code := lowered("1.3.0", head, bump_only_release)
		msgs := g2_back_msgs(with_code)
		count(msgs) == 1
		has(msgs, sprintf("G2: the TOC version changed (1.3.0 to %s) without rising.", [head]))
		some m in msgs
		contains(m, "not below the last released version (1.3.0)")
		contains(m, "publish a new, higher one")
		without_code := lowered("1.3.0", head, tools_only_bump)
		count(g2_back_msgs(without_code)) == 1
		count(g2_back_msgs(lowered("1.4.0", head, clean))) == 1
	}
}

# v1.3.0 is tagged; 1.3.1 and 1.4.0 were bumps that were never released.
test_g2_a_version_goes_back_to_any_unreleased_bump_or_the_release if {
	count(deny) == 0 with input as lowered("1.4.0", "1.3.1", clean)
	count(deny) == 0 with input as lowered("1.4.0", "1.3.0", clean)
	count(deny) == 0 with input as lowered("1.3.1", "1.3.0", clean)
	every head in ["1.2.0", "1.3.0-beta", "1.2.9-rc.1"] {
		count(g2_back_msgs(lowered("1.4.0", head, clean))) == 1
	}
	# not raised by its numbers, yet higher in semver order: not a step back, so denied
	count(g2_back_msgs(lowered("1.4.0-beta", "1.4.0", clean))) == 1
}

test_g2_a_version_that_does_not_parse_is_denied if {
	count(g2_back_msgs(lowered("1.4.0", "1.3.0", object.union(clean, {"tag_version": "1.3"})))) == 1
	count(g2_back_msgs(lowered("1.4.0", "1.3", clean))) == 1
}

test_g2_a_tag_without_a_version_line_is_named if {
	msgs := g2_back_msgs(lowered("1.4.0", "1.3.0", object.union(clean, {"tag_version": null})))
	count(msgs) == 1
	some m in msgs
	contains(m, "(the last release tag (v1.3.0) has no version line in CheckThat/CheckThat_Vanilla.toc)")
	not contains(m, "there is no release tag")
}

test_g2_an_unchanged_version_never_reads_changed_from_x_to_x if {
	# version.changed is true because the Camelot TOC differs, but the Vanilla version stayed
	inp := object.union(clean, {"toc": {"CheckThat/CheckThat_Vanilla.toc": "1.3.0", "CheckThat/CheckThat_Camelot.toc": "1.2.0"}, "version": {"base": "1.3.0", "head": "1.3.0", "changed": true, "raised": false, "major_raised": false}})
	msgs := deny with input as inp
	count(msgs) == 1
	has(msgs, "G2: CheckThat/CheckThat_Camelot.toc says version 1.2.0")
	every m in msgs {
		not contains(m, "(1.3.0 to 1.3.0)")
	}
}

test_g2_a_revert_takes_its_changelog_section_and_contract_with_it if {
	section := lowered("1.4.0", "1.3.0", object.union(clean, {"changelog": object.union(clean.changelog, {"top_version": "1.4.0"})}))
	m1 := g2_msgs(section)
	count(m1) == 1
	has(m1, "G2: the TOC version goes back to 1.3.0 but the top CHANGELOG.md section is ## 1.4.0.")
	contract := object.union(lowered("1.4.0", "1.3.0", clean), {"contract_version": "1.4.0"})
	m2 := g2_msgs(contract)
	count(m2) == 1
	has(m2, "G2: the TOC version goes back to 1.3.0 but docs/agent-integration.md says checkthat: 1.4.0.")
	# at or below the new version passes; one that does not parse is denied
	count(deny) == 0 with input as object.union(lowered("1.4.0", "1.3.1", clean), {"changelog": object.union(clean.changelog, {"top_version": "1.3.1"})})
	bad := object.union(lowered("1.4.0", "1.3.0", clean), {"contract_version": "next"})
	has(g2_msgs(bad), "G2: the TOC version goes back to 1.3.0 but docs/agent-integration.md says checkthat: next.")
}

test_g2_a_lowered_version_without_a_release_tag_is_denied if {
	inp := lowered("1.4.0", "1.3.0", object.union(clean, {"last_tag": null, "tag_version": null}))
	msgs := g2_msgs(inp)
	count(msgs) == 1
	some m in msgs
	contains(m, "(there is no release tag)")
}

test_g2_warning_lists_every_addon_file_when_the_version_did_not_change if {
	inp := object.union(code_only, {"changed": ["CheckThat/CheckThat_Vanilla.toc", "CheckThat/Model/Run.lua", "tests/test_run.lua"]})
	msgs := warn with input as inp
	some m in msgs
	contains(m, "(CheckThat/CheckThat_Vanilla.toc, CheckThat/Model/Run.lua)")
	# a TOC-only change, such as a new Interface line in both TOC files, warns too
	toc_only := warn with input as object.union(clean, {"changed": ["CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc"]})
	count(toc_only) == 1
	has(toc_only, "G2: files under CheckThat/ changed (CheckThat/CheckThat_Camelot.toc, CheckThat/CheckThat_Vanilla.toc)")
}

test_g2_a_revert_warns_only_about_addon_files_beyond_the_tocs if {
	revert := lowered("1.4.0", "1.3.0", object.union(clean, {"changed": ["CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc"]}))
	count(warn) == 0 with input as revert
	with_code := lowered("1.4.0", "1.3.0", object.union(clean, {"changed": ["CheckThat/CheckThat_Vanilla.toc", "CheckThat/Model/Run.lua"]}))
	msgs := warn with input as with_code
	has(msgs, "G2: files under CheckThat/ changed (CheckThat/Model/Run.lua)")
}

test_g2_bump_only_release_still_needs_the_changelog_and_the_contract if {
	no_section := object.union(bump_only_release, {"changelog": {"edited": false, "top_version": "1.3.0", "new_headings": [], "entries": [], "other": [], "empty_sections": []}})
	g3 := deny with input as no_section
	has(g3, "G3:")
	g5 := deny with input as object.union(bump_only_release, {"contract_version": "1.3.0"})
	has(g5, "G5:")
}

test_g2_bump_only_release_needs_both_tocs_to_match if {
	msgs := deny with input as object.union(bump_only_release, {"toc": {"CheckThat/CheckThat_Vanilla.toc": "1.4.0", "CheckThat/CheckThat_Camelot.toc": "1.3.0"}})
	some m in msgs
	startswith(m, "G2:")
	contains(m, "CheckThat_Camelot.toc says version 1.3.0")
}

test_g2_tocs_differ if {
	msgs := deny with input as object.union(release, {"toc": {"CheckThat/CheckThat_Vanilla.toc": "1.4.0", "CheckThat/CheckThat_Camelot.toc": "1.3.0"}})
	some m in msgs
	startswith(m, "G2:")
	contains(m, "CheckThat_Camelot.toc says version 1.3.0")
}

test_g2_code_with_a_bump_passes_and_a_test_is_still_needed if {
	count(deny) == 0 with input as release
	g6 := deny with input as object.union(release, {"added_or_modified": []})
	has(g6, "G6:")
}

test_g2_library_update_with_bump_passes if {
	lib := object.union(release, {"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "CheckThat/Libs/AceDB-3.0/AceDB-3.0.lua", "docs/agent-integration.md"]})
	count(deny) == 0 with input as lib
}

# G3
test_g3_bump_without_section if {
	msgs := deny with input as object.union(release, {"changelog": {"edited": false, "top_version": "1.3.0", "new_headings": [], "entries": [], "other": [], "empty_sections": []}})
	some m in msgs
	startswith(m, "G3:")
	contains(m, "## 1.4.0")
}

test_g3_section_without_bump if {
	msgs := deny with input as object.union(clean, {"changed": ["CHANGELOG.md"], "changelog": {"edited": true, "top_version": "1.4.0", "new_headings": ["1.4.0"], "entries": [], "other": [], "empty_sections": []}})
	has(msgs, "G3:")
}

# G4
test_g4_missing_prefix if {
	cl := object.union(release.changelog, {"entries": [{"text": "- A thing.", "prefix": null, "sentences": []}]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	has(msgs, "G4:")
}

test_g4_unknown_prefix if {
	cl := object.union(release.changelog, {"entries": [{"text": "- Added: x", "prefix": "Added", "sentences": []}]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	some m in msgs
	contains(m, "- Added: x")
}

test_g4_wrong_order if {
	cl := object.union(release.changelog, {"entries": [
		{"text": "- Fixed: x", "prefix": "Fixed", "sentences": []},
		{"text": "- New: y", "prefix": "New", "sentences": []},
	]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	some m in msgs
	startswith(m, "G4:")
	contains(m, "- New: y")
}

test_g4_long_sentence if {
	cl := object.union(release.changelog, {"entries": [{"text": "- New: long", "prefix": "New", "sentences": [{"words": 24, "start": "One two three four five six"}]}]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	some m in msgs
	startswith(m, "G4:")
	contains(m, "One two three four five six")
	contains(m, "24 words")
}

test_g4_twenty_words_pass if {
	cl := object.union(release.changelog, {"entries": [{"text": "- New: ok", "prefix": "New", "sentences": [{"words": 20, "start": "a"}]}]})
	count(deny) == 0 with input as object.union(release, {"changelog": cl})
}

test_g4_other_line_blocks if {
	cl := object.union(release.changelog, {"other": [{"text": "* New: star bullet", "section": "1.4.0"}]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	some m in msgs
	startswith(m, "G4:")
	contains(m, "* New: star bullet")
	contains(m, "## 1.4.0")
}

test_g4_empty_section_blocks if {
	cl := object.union(release.changelog, {"entries": [], "empty_sections": ["1.4.0"]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	some m in msgs
	startswith(m, "G4:")
	contains(m, "## 1.4.0 has no entry")
}

test_g4_order_is_checked_in_each_section if {
	cl := object.union(release.changelog, {"new_headings": ["1.4.0", "1.3.5"], "entries": [
		{"text": "- Fixed: x", "section": "1.4.0", "prefix": "Fixed", "sentences": []},
		{"text": "- New: y", "section": "1.3.5", "prefix": "New", "sentences": []},
	]})
	count(deny) == 0 with input as object.union(release, {"changelog": cl})
}

test_g4_order_still_blocks_inside_a_section if {
	cl := object.union(release.changelog, {"entries": [
		{"text": "- Fixed: x", "section": "1.4.0", "prefix": "Fixed", "sentences": []},
		{"text": "- New: y", "section": "1.4.0", "prefix": "New", "sentences": []},
	]})
	msgs := deny with input as object.union(release, {"changelog": cl})
	some m in msgs
	contains(m, "- New: y")
}

# G5
test_g5_one_contract_revision_per_pr if {
	count(deny) == 0 with input as clean
	count(deny) == 0 with input as object.union(clean, {"contract_doc": {"head": 9}})
	every n in [7, 10, 104, 8.5] {
		has(deny, "G5:") with input as object.union(clean, {"contract_doc": {"head": n}})
	}
}

test_g5_invalid_contract_facts_block if {
	rest := object.remove(clean, {"contract_doc"})
	every value in [null, "8", {}, {"base": 8}, {"head": 9}, {"base": null, "head": 9}, {"base": 8, "head": null}, {"base": "8", "head": 9}, {"base": 8, "head": "9"}] {
		has(deny, "G0:") with input as object.union(rest, {"contract_doc": value})
	}
	has(deny, "G0:") with input as rest
}

test_g5_contract_left_behind if {
	msgs := deny with input as object.union(release, {"contract_version": "1.3.0"})
	some m in msgs
	startswith(m, "G5:")
	contains(m, "1.4.0")
	contains(m, "checkthat: 1.3.0")
}

# G6
test_g6_code_without_test if {
	msgs := deny with input as object.union(release, {"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "CheckThat/UI/Card.lua", "docs/agent-integration.md"], "added_or_modified": ["CheckThat/UI/Card.lua"]})
	some m in msgs
	startswith(m, "G6:")
	contains(m, "CheckThat/UI/Card.lua")
}

test_g6_python_test_counts if {
	ok := object.union(release, {"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "CheckThat/UI/Card.lua", "docs/agent-integration.md", "tools/test_ct.py"], "added_or_modified": ["CheckThat/UI/Card.lua", "tools/test_ct.py"]})
	count(deny) == 0 with input as ok
}

test_g6_selftest_plan_counts if {
	ok := object.union(release, {"changed": ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "CheckThat/UI/Card.lua", "docs/agent-integration.md", "plans/selftest.yaml"], "added_or_modified": ["CheckThat/UI/Card.lua", "plans/selftest.yaml"]})
	count(deny) == 0 with input as ok
}

card_changed := ["CHANGELOG.md", "CheckThat/CheckThat_Camelot.toc", "CheckThat/CheckThat_Vanilla.toc", "CheckThat/UI/Card.lua", "docs/agent-integration.md"]

test_g6_deleted_test_does_not_count if {
	msgs := deny with input as object.union(release, {"changed": array.concat(card_changed, ["tests/test_old.lua"]), "added_or_modified": ["CheckThat/UI/Card.lua"]})
	some m in msgs
	startswith(m, "G6:")
}

test_g6_fixture_only_does_not_count if {
	msgs := deny with input as object.union(release, {"changed": array.concat(card_changed, ["tests/fixtures/run.json"]), "added_or_modified": ["CheckThat/UI/Card.lua", "tests/fixtures/run.json"]})
	some m in msgs
	startswith(m, "G6:")
}

test_g6_modified_test_counts if {
	ok := object.union(release, {"changed": array.concat(card_changed, ["tests/test_card.lua"]), "added_or_modified": ["CheckThat/UI/Card.lua", "tests/test_card.lua"]})
	count(deny) == 0 with input as ok
}

test_g6_helpers_and_replay_hooks_count if {
	every p in ["tests/level9_helpers.lua", "tests/replay/checkthat-0.17.lua"] {
		count(deny) == 0 with input as object.union(release, {"changed": array.concat(card_changed, [p]), "added_or_modified": ["CheckThat/UI/Card.lua", p]})
	}
}

# G7
test_g7_removed_key if {
	msgs := deny with input as object.union(clean, {"schemas": [{"file": "schema/run-results.schema.json", "kind": "removed", "pointer": "/properties/runId"}]})
	some m in msgs
	startswith(m, "G7:")
	contains(m, "/properties/runId")
}

test_g7_major_bump_allows if {
	major := object.union(release, {"version": {"base": "1.3.0", "head": "2.0.0", "changed": true, "raised": true, "major_raised": true}, "toc": both_tocs("2.0.0"), "contract_version": "2.0.0", "changelog": object.union(release.changelog, {"top_version": "2.0.0", "new_headings": ["2.0.0"]}), "schemas": [{"file": "schema/run-results.schema.json", "kind": "removed", "pointer": "/properties/runId"}]})
	count(deny) == 0 with input as major
}

test_g7_added_optional_key_passes if {
	# an added optional key gives no schema fact (tools/test_gates.py checks that side)
	count(deny) == 0 with input as object.union(clean, {"changed": ["schema/test-plan.schema.json"]})
}

# G8
test_g8_released_entry_edit_warns if {
	inp := object.union(clean, {"changed": ["CHANGELOG.md"], "changelog": {"edited": true, "top_version": "1.3.0", "new_headings": [], "entries": [], "other": [], "empty_sections": []}})
	count(deny) == 0 with input as inp
	msgs := warn with input as inp
	has(msgs, "G8:")
}

# G9
test_g9_slash_without_docs_warns if {
	inp := object.union(release, {"changed": array.concat(release.changed, ["CheckThat/Core/Slash.lua"])})
	count(deny) == 0 with input as inp
	msgs := warn with input as inp
	some m in msgs
	startswith(m, "G9:")
	contains(m, "docs/commands.md")
}

test_g9_options_without_settings_warns if {
	msgs := warn with input as object.union(release, {"changed": array.concat(release.changed, ["CheckThat/Options/Panel.lua"])})
	some m in msgs
	contains(m, "docs/settings.md")
}

test_g9_docs_changed_no_warn if {
	inp := object.union(release, {"changed": array.concat(release.changed, ["CheckThat/Core/Slash.lua", "docs/commands.md"])})
	count(warn) == 0 with input as inp
}

# G10
test_g10_a_deferral_without_an_issue_warns if {
	inp := object.union(clean, {"deferrals": [
		{"file": "openspec/changes/archive/2026-12-08-x/design.md", "line": 9, "kind": "no issue", "text": "- Later work."},
		{"file": "openspec/changes/archive/2026-12-08-x/design.md", "line": 12, "kind": "unopened", "text": "- Issue to open: more."},
	]})
	count(deny) == 0 with input as inp
	msgs := warn with input as inp
	some a in msgs
	startswith(a, "G10: openspec/changes/archive/2026-12-08-x/design.md:9 is a Non-Goals line")
	some b in msgs
	startswith(b, "G10: openspec/changes/archive/2026-12-08-x/design.md:12 says an issue is still to open")
}

test_g10_a_deferral_with_no_line_number_blocks if {
	msgs := deny with input as object.union(clean, {"deferrals": [{"file": "d.md", "kind": "no issue", "text": "- x"}]})
	has(msgs, "G0: deferrals[0] has no number line")
}

test_g2_invalid_rising_version_blocks if {
	v := "2.bad"
	facts := object.union(release, {
		"version": object.union(release.version, {"head": v, "major_raised": true}),
		"toc": both_tocs(v),
		"contract_version": v,
		"changelog": object.union(release.changelog, {"top_version": v, "new_headings": [v]}),
	})
	has(deny, "G2:") with input as facts
}

test_g2_claimed_rise_to_same_version_blocks if {
	facts := object.union(release, {"version": object.union(release.version, {"base": release.version.head})})
	has(deny, "G2:") with input as facts
}

test_g7_minor_bump_with_false_major_flag_blocks if {
	facts := object.union(release, {
		"version": object.union(release.version, {"major_raised": true}),
		"schemas": [{"file": "schema/run-results.schema.json", "kind": "removed", "pointer": "/properties/runId"}],
	})
	has(deny, "G7:") with input as facts
}
