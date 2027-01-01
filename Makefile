.PHONY: test test-fast test-lua test-uisource test-py test-py-fast test-rego gates hooks verify build builtin check install-skill build-plugin build-toolkit toolkit-inputs mutate

PY := .venv/bin/python
ifeq ($(OS),Windows_NT)
PYTHON3 ?= python
else
PYTHON3 ?= python3
endif
# JOBS=N sets the number of parallel test processes for make test (default: the number of cores, at most 8; JOBS=1 runs one at a time).
JOBS ?=
# The test processes share their decoded JSON files here (tests/decoded_json.lua). CT_DECODED= turns it off.
CT_DECODED ?= $(CURDIR)/build/decoded
export CT_DECODED
AGENT ?= claude
SKILL_DIR ?=
BIN_DIR ?=

# make test: the whole suite. It runs in order, never in parallel with itself: the Lua tests read the plans make build compiles, and
# the Python tests read build/export-runs.json and build/hits-run.json that tests/test_export_schema.lua and tests/test_hits.lua write.
# Inside each step the files (Lua) and the test classes (Python) run in parallel, each in its own process.
test: build
	@$(MAKE) --no-print-directory CT_BUILT=1 test-lua
	@$(MAKE) --no-print-directory test-py
	@$(MAKE) --no-print-directory test-rego

# Each CI partition starts with its own checkout. Never let missing Lua outputs become Python skips.
.PHONY: ci-lua ci-python
ci-lua: build
	@luajit tests/run.lua --shard $(SHARD) $(if $(JOBS),-j $(JOBS))

ci-python: build
	@rm -f build/export-runs.json build/hits-run.json build/ctprobe-gaps-run.json
	@luajit tests/test_export_schema.lua
	@luajit tests/test_hits.lua
	@luajit tests/test_ctprobe_gaps.lua
	@for file in build/export-runs.json build/hits-run.json build/ctprobe-gaps-run.json; do \
	  test -s "$$file" || { echo "missing or empty Lua fixture: $$file"; exit 1; }; done
	@PYTHONDONTWRITEBYTECODE=1 $(PY) tools/run_py_tests.py --shard $(SHARD) $(if $(JOBS),-j $(JOBS))

# The player addon's own tests, run like those of any other addon: CT is the ct to use, such as an older or newer release.
.PHONY: test-ct
CT ?= python3 tools/ct.py
test-ct:
	@$(CT) test CheckThat --tests tests/ct

# Development requires a single explicit test file. Never fall back to discovery.
test-fast:
	@test -n "$(strip $(FOCUS))" && test -f "tests/$(FOCUS)" || { echo "Use make test-fast FOCUS=test_plan.lua" >&2; exit 2; }
	@luajit tests/run.lua "$(FOCUS)"

# The tests that the change since BASE (default: the merge base with origin/main) can affect, with the reason for each one (#1087).
# LIST=1 only prints them. make test-affected-record runs the suite once (about 15 minutes) and saves which test calls which function.
.PHONY: test-affected test-affected-record
test-affected: $(if $(LIST),,build)
	@$(PY) tools/affected.py $(if $(BASE),--base $(BASE)) $(if $(LIST),,--run) $(if $(JOBS),-j $(JOBS))
test-affected-record:
	@$(PY) tools/affected.py record $(if $(JOBS),-j $(JOBS))

.PHONY: ci integration test-full mutation-check
ci: build check build-toolkit
	@conftest verify --no-color --policy policy
	@luajit tests/run.lua test_plan.lua
	@luajit tests/run.lua test_options_ltt.lua
	@$(PY) -m unittest tools.test_ct.Validate
	@$(PY) tools/verify_toolkit.py $(TOOLKIT_ZIP)

# Derive the exact archive even when older versions remain in build/.
TOOLKIT_ZIP = build/CheckThat-toolkit-$$(cat build/toolkit/ct-test-plan/ct/VERSION).zip
integration: build-toolkit
	@$(PY) tools/verify_toolkit.py --plans $(TOOLKIT_ZIP)
	@$(PY) tools/ui_source.py --toolkit $(TOOLKIT_ZIP)

mutation-check: build
	@base=$$(git merge-base HEAD "$(or $(GATE_BASE),origin/main)") || exit 1; \
	if [ "$$base" = "$$(git rev-parse HEAD)" ]; then base=$$(git rev-parse HEAD^1) || exit 1; fi; \
	$(PY) tools/mutate.py --compare-base "$$base" --jobs 2 --runner "luajit tests/run.lua --addon" --limit 20 --seed 1 --timeout 60

test-full:
	@command -v conftest >/dev/null
	@$(MAKE) verify
	@$(MAKE) integration
	@CT_UI_SOURCE_ERA=$(CURDIR)/build/wus-classic_era CT_UI_SOURCE_FOREVER=$(CURDIR)/build/wus-forever $(MAKE) test-uisource CT_BUILT=1 REQUIRED=1
	@$(MAKE) mutation-check

PLANS := dontdothat selftest checkthat-0.8 checkthat-0.16 checkthat-0.17 checkthat-0.20 checkthat-0.20.1 checkthat-0.21 checkthat-1.1 checkthat-1.1-probes-captures checkthat-0.16-picker checkthat-picker-fixture checkthat-openrun.owner checkthat-openrun.viewer sounds collect-session collect-fresh collect-checks collect-retry collect-v20 collect-v21 compare-forever compare-era sample ctprobe-forever ctprobe-session journal-new journal-low journal-high journal-together
BUILT_PLANS := $(patsubst %,build/plans/%.ct,$(PLANS)) build/plans/keepthat.ct build/plans/lootcheck.ct

build: $(BUILT_PLANS)

build/plans/%.ct: plans/%.yaml tools/ct.py schema/test-plan.schema.json schema/test-plan-v2.schema.json
	@mkdir -p build/plans
	@$(PY) tools/ct.py compile $< -o $@

# the Lua tests open build/plans/keepthat.ct, built from a fixture because KeepThat owns its plan
build/plans/keepthat.ct: tests/fixtures/keepthat.yaml tools/ct.py schema/test-plan.schema.json
	@mkdir -p build/plans
	@$(PY) tools/ct.py compile $< -o $@

build/plans/lootcheck.ct: examples/LootCheck/plans/rendered.yaml tools/ct.py schema/test-plan.schema.json schema/test-plan-v2.schema.json
	@mkdir -p build/plans
	@$(PY) tools/ct.py compile $< -o $@

# The self-test plan the addon ships (#246). Run after changing plans/selftest.yaml; tools/test_ct.py fails until you do.
builtin: build
	@{ echo '-- Generated by make builtin from plans/selftest.yaml. Do not edit: tools/test_ct.py fails when it differs from the compiled plan.'; \
	  echo 'local _, ns = ...'; echo ''; echo 'ns.BuiltIn = {'; printf '    selftest = "%s",\n' "$$(tr -d '\n' < build/plans/selftest.ct)"; echo '}'; } > CheckThat/Model/BuiltIn.lua

# luajit tests/run.lua [file-pattern [test-name]] runs a subset (an unmatched test name fails); each file also runs alone: luajit tests/test_json.lua
test-lua: $(if $(CT_BUILT),,build)
	@luajit tests/run.lua $(if $(JOBS),-j $(JOBS))

.PHONY: ui-source
ui-source:
	@$(PY) tools/ui_source.py $(if $(BASE),--base "$(BASE)")

# #417: run the level 9 tests with CT_UI_SOURCE_ERA / CT_UI_SOURCE_FOREVER configured. test-full runs it on the pinned sources (#1072).
# REQUIRED=1 fails when a pinned source is missing or changed. SHARD=1/4 runs one part (.github/workflows/ui-source.yml).
test-uisource: $(if $(CT_BUILT),,build)
	@$(if $(REQUIRED),$(PY) tools/ui_source.py --verify)
	@if [ -z "$$CT_UI_SOURCE_ERA" ] && [ -z "$$CT_UI_SOURCE_FOREVER" ]; then \
	  echo "skip: set CT_UI_SOURCE_ERA and/or CT_UI_SOURCE_FOREVER to run test-uisource"; \
	else \
	  CT_UI_SOURCE_ALLOW_TESTS=1 luajit tests/run.lua $(if $(SHARD),--shard $(SHARD)) test_level $(if $(JOBS),-j $(JOBS)); \
	fi

# On demand, never part of make test: change CheckThat/ one small way at a time and list the changes the tests miss.
# make mutate LIMIT=300 (a seeded sample; LIMIT=0 runs every mutant, about 5500) FILES='CheckThat/Core/*.lua'
mutate: build
	@$(PY) tools/mutate.py --limit $(or $(LIMIT),100) $(if $(FILES),--files '$(FILES)')

# After test-lua: two tests read the files the Lua tests write (see test) and skip when they are missing.
test-py:
	@PYTHONDONTWRITEBYTECODE=1 $(PY) tools/run_py_tests.py $(if $(JOBS),-j $(JOBS))

# The change-gate rule tests (policy/gates_test.rego). Skipped with one line when conftest is not installed; CI installs it.
test-rego:
	@if command -v conftest >/dev/null 2>&1; then conftest verify --no-color --policy policy; else echo "skip: conftest is not installed, so the policy/ rule tests did not run (see docs/maintaining.md)"; fi

# The change gates (policy/gates.rego) on this branch against its base (GATE_BASE, else the merge base with origin/main).
gates:
	@python3 tools/gates.py check

# Opt-in: run the change gates in git too (.githooks: pre-commit and pre-push). Undo: git config --unset core.hooksPath
hooks:
	@git config core.hooksPath .githooks && echo "git now runs the change gates before a commit and a push (.githooks)"

# make test and make check, then build/verify.json for the tree they tested. git push and git tag in Claude Code need it.
verify:
	@rm -f build/verify.json; before=$$(python3 tools/gates.py tree) || exit 2; t=0; c=0; \
	$(MAKE) --no-print-directory test || t=$$?; \
	$(MAKE) --no-print-directory check || c=$$?; \
	python3 tools/gates.py stamp --test $$t --check $$c --tree $$before

test-py-fast:
	@PYTHONDONTWRITEBYTECODE=1 $(PY) tools/run_py_tests.py --fast $(if $(JOBS),-j $(JOBS))

# Install the ct-test-plan, ct-verify and ct-write-tests skills with everything they run, outside this checkout: the skill text,
# a bundle of the plan tools (same layout as the checkout), and a private Python with PyYAML and
# jsonschema. AGENT selects the user-scope skills folder (claude, codex, agy, all, or a comma/space list; default claude);
# SKILL_DIR overrides AGENT with an explicit folder; SKILL_NO_VENV=1 skips the pip step (tests).
BUNDLE := README.md CHANGELOG.md LICENSE CONTRIBUTING.md tools/ct.py tools/slots.py tools/mutate.py tools/verify_addon.py tools/check_report.py tools/corpus_scan.py tools/ui_source.py tools/coverage.py tools/model-scopes.json tools/coverage_probe.lua tools/coverage_lod.lua tools/ct tools/ct.cmd schema/test-plan.schema.json $(wildcard docs/*.md) $(wildcard docs/contracts/*.md) $(wildcard docs/images/*.png) openspec/specs/test-plan-format/spec.md tools/sv2json.lua tools/replay_sv.lua tools/entry_runner.lua tools/addon_test.lua tools/ct_zygote.lua tools/bin_cache.lua tools/fork_tests.lua tools/saved_file.lua $(wildcard tools/visual/*.py tools/visual/*.lua tools/visual/*.html tools/visual/*.cjs) tools/dump_options.lua tools/lua51_check.lua tools/secret_guard.lua tests/harness.lua tests/surface_data.lua $(wildcard tests/fake_*.lua) tests/replay.lua tests/replay_plan.lua requirements.txt tools/ct_tui.py requirements-tui.txt tests/manifests/README.md
# The whole addon folder: the fake client loads it for flow replay and the offline block. tools/events holds the
# clients' event lists (offline level 4) and tools/clients their surfaces (level 5). Census manifests stay local and
# are never bundled. Only the author entry and its shared modules ship. Keep imports and offline comparisons working.
BUNDLE += tools/ctprobe/author/README.md tools/ctprobe/author/CTProbe/CTProbe.lua \
          tools/ctprobe/author/CTProbe/CTProbe_Vanilla.toc tools/ctprobe/author/CTProbe/CTProbe_Camelot.toc \
          tools/ctprobe/CTProbe/Recorder.lua tools/ctprobe/CTProbe/ProbeLists.lua tools/ctprobe/CTProbe/FreezeWrites.lua \
          tools/ctprobe/behavior/test_behavior.lua tools/ctprobe/freeze_writes/test_freeze_writes.lua \
          tools/ctprobe/table_keys/test_table_keys.lua tools/ctprobe/gaps.json
BUNDLE += tools/plan_check.py tools/plan_observer.lua schema/test-plan-v2.schema.json docs/stock-windows.html examples/README.md
BUNDLE_DIR := CheckThat tools/events tools/clients tools/recordings tests/fixtures/Seeded examples/HelloCT examples/RowCheck examples/LootCheck examples/PaintCheck evals/ct-test-plan/fixtures/SampleAddon

# Keep bundle lists out of recipe command lines, which can exceed Windows shell limits.
export BUNDLE BUNDLE_DIR PYTHON3

toolkit-inputs:
	@printf '%s\n' $$BUNDLE $$BUNDLE_DIR

install-skill:
	@AGENT="$(AGENT)" SKILL_DIR="$(SKILL_DIR)" BIN_DIR="$(BIN_DIR)" SKILL_NO_VENV="$$SKILL_NO_VENV" sh tools/install-skill.sh

# Build the Claude Code plugin (skills + tools bundle) into build/plugin. Skills are named plan and verify there, so the
# commands read /checkthat:plan and /checkthat:verify. Load it with: claude --plugin-dir build/plugin
PLUGIN_DIR ?= build/plugin

build-plugin:
	@rm -rf "$(PLUGIN_DIR)" && mkdir -p "$(PLUGIN_DIR)/.claude-plugin" "$(PLUGIN_DIR)/skills" || exit 1; \
	for pair in ct-test-plan:plan ct-verify:verify ct-write-tests:write-tests; do src=$${pair%%:*}; dst=$${pair##*:}; \
	  cp -R "skills/$$src" "$(PLUGIN_DIR)/skills/$$dst" || { echo "build-plugin: copying $$src failed" >&2; exit 1; }; \
	  for md in "skills/$$src"/*.md; do \
	    own=; if [ "$$dst" = write-tests ]; then own="-e s/ct-write-tests/write-tests/g"; fi; \
	    sed -e 's/ct-test-plan/plan/g' -e 's/ct-verify/verify/g' $$own "$$md" > "$(PLUGIN_DIR)/skills/$$dst/$$(basename "$$md")" || exit 1; \
	  done; \
	done; \
	"$$PYTHON3" tools/bundle.py "$(PLUGIN_DIR)/skills/plan/ct" || exit 1; \
	ver=$$(cat "$(PLUGIN_DIR)/skills/plan/ct/VERSION"); sha=$$(git rev-parse --short=12 HEAD 2>/dev/null); ver="$$ver$${sha:++$$sha}"; \
	printf '{\n  "name": "checkthat",\n  "version": "%s",\n  "description": "Write offline Lua tests, draft CheckThat test plans, and verify finished runs.",\n  "license": "MIT"\n}\n' "$$ver" > "$(PLUGIN_DIR)/.claude-plugin/plugin.json"; \
	echo "built $(PLUGIN_DIR)"

# Build the agent-neutral toolkit: ct-test-plan, ct-verify and ct-write-tests in the install-skill layout, without a private Python,
# in build/toolkit, zipped to build/CheckThat-toolkit-<version>.zip (beside TOOLKIT_DIR). Unzip it into any skills folder.
TOOLKIT_DIR ?= build/toolkit

build-toolkit:
	@case "$(CURDIR)/" in "$(patsubst %/,%,$(abspath $(TOOLKIT_DIR)))/"*) echo "TOOLKIT_DIR must not be this checkout or a folder above it" >&2; exit 1;; esac; \
	rm -rf "$(TOOLKIT_DIR)" && mkdir -p "$(TOOLKIT_DIR)" || exit 1; \
	cp -R skills/ct-test-plan "$(TOOLKIT_DIR)/ct-test-plan" && cp -R skills/ct-verify "$(TOOLKIT_DIR)/ct-verify" && cp -R skills/ct-write-tests "$(TOOLKIT_DIR)/ct-write-tests" || { echo "build-toolkit: copying the skills failed" >&2; exit 1; }; \
	"$$PYTHON3" tools/bundle.py "$(TOOLKIT_DIR)/ct-test-plan/ct" || exit 1; \
	ver=$$(cat "$(TOOLKIT_DIR)/ct-test-plan/ct/VERSION"); zip="$(dir $(patsubst %/,%,$(TOOLKIT_DIR)))CheckThat-toolkit-$$ver"; rm -f "$$zip.zip"; \
	"$$PYTHON3" -c 'import shutil, sys; shutil.make_archive(sys.argv[1], "zip", sys.argv[2])' "$$zip" "$(TOOLKIT_DIR)" || { echo "build-toolkit: zipping failed" >&2; exit 1; }; \
	echo "built $$zip.zip"

# The same checks the release workflow runs.
check:
	@for toc in CheckThat/CheckThat_*.toc; do sh tools/check-toc.sh "$$toc" || exit 1; done
	@sh tools/check-tocs-match.sh
	@bash tools/check-embeds.sh
	@$(PYTHON3) tools/check_ltt.py
	@sh tools/check-version.sh
	@luajit tools/lua51_check.lua --globals CheckThat/CheckThat_Vanilla.toc CheckThat/CheckThat_Camelot.toc

include $(dir $(firstword $(MAKEFILE_LIST)))tools/verification.mk
