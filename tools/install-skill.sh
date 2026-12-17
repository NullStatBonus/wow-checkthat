#!/bin/sh
# Installs ct-test-plan and ct-verify with the plan-tools bundle and a private Python venv.
# Usage (from the checkout root, invoked by make install-skill):
#   AGENT=claude|codex|agy|all (or comma/space-separated list)
#   SKILL_DIR=<dir> (optional; overrides AGENT)
#   BIN_DIR=<dir> (optional; links the ct launcher)
#   SKILL_NO_VENV=1 (optional; skips python3 -m venv and pip install)
#   sh tools/install-skill.sh "BUNDLE_FILES" "BUNDLE_DIRS"

bundle_files=$1
bundle_dirs=$2

root=$(pwd -P) || exit 1

bin=""
if [ -n "$BIN_DIR" ]; then
    case "$BIN_DIR" in
        "~"*) echo "BIN_DIR starts with ~: the shell did not expand it; use \$HOME/bin" >&2; exit 1 ;;
    esac
    mkdir -p "$BIN_DIR" || exit 1
    bin=$(cd "$BIN_DIR" && pwd -P) || exit 1
    case "$bin/" in
        "$root"/*) echo "BIN_DIR must be outside this checkout" >&2; exit 1 ;;
    esac
fi

tmp=""
tmp2=""
trap 'rm -rf "$tmp" "$tmp2"' EXIT

first_dest=""

install_one() {
    target=$1
    case "$target" in
        "~"*) echo "SKILL_DIR starts with ~: the shell did not expand it; use \$HOME/..." >&2; exit 1 ;;
    esac
    mkdir -p "$target" || exit 1
    dest=$(cd "$target" && pwd -P) || exit 1
    case "$dest/" in
        "$root"/*) echo "SKILL_DIR must be outside this checkout" >&2; exit 1 ;;
    esac

    tmp=$(mktemp -d "$dest/.ct-test-plan.XXXXXX") || exit 1
    tmp2=$(mktemp -d "$dest/.ct-verify.XXXXXX") || exit 1
    cp -R skills/ct-test-plan/. "$tmp" && cp -R skills/ct-verify/. "$tmp2" || {
        echo "install-skill: copying the skills failed" >&2
        exit 1
    }
    sh tools/bundle.sh "$tmp/ct" "$bundle_files" "$bundle_dirs" || exit 1
    if [ -z "$SKILL_NO_VENV" ]; then
        "${PYTHON3:-python3}" -m venv "$tmp/.venv" || {
            echo "install-skill: creating the Python environment failed (need python3 with venv)" >&2
            exit 1
        }
        venv_python="$tmp/.venv/bin/python"
        if [ ! -x "$venv_python" ]; then
            venv_python="$tmp/.venv/Scripts/python.exe"
        fi
        "$venv_python" -m pip install -q --disable-pip-version-check -r "$tmp/ct/requirements.txt" || {
            echo "install-skill: installing PyYAML and jsonschema failed (need network access)" >&2
            exit 1
        }
    fi
    rm -rf "$dest/ct-test-plan" "$dest/ct-verify" && mv "$tmp" "$dest/ct-test-plan" && mv "$tmp2" "$dest/ct-verify" || {
        echo "install-skill: replacing the earlier copy failed" >&2
        exit 1
    }
    tmp=""
    tmp2=""
    echo "installed ct-test-plan and ct-verify to $dest"
    if [ -z "$first_dest" ]; then
        first_dest=$dest
    fi
}

if [ -n "$SKILL_DIR" ]; then
    install_one "$SKILL_DIR"
else
    agents_raw=$(printf '%s' "${AGENT:-claude}" | tr ',' ' ')
    resolved=""
    for a in $agents_raw; do
        case "$a" in
            claude|codex|agy)
                case " $resolved " in
                    *" $a "*) ;;
                    *) resolved="$resolved $a" ;;
                esac
                ;;
            all)
                for one in claude codex agy; do
                    case " $resolved " in
                        *" $one "*) ;;
                        *) resolved="$resolved $one" ;;
                    esac
                done
                ;;
            *)
                echo "install-skill: unknown AGENT '$a' (expected claude, codex, agy, or all)" >&2
                exit 1
                ;;
        esac
    done
    if [ -z "$resolved" ]; then
        echo "install-skill: AGENT is empty (expected claude, codex, agy, or all)" >&2
        exit 1
    fi
    for a in $resolved; do
        case "$a" in
            claude) install_one "$HOME/.claude/skills" ;;
            codex)  install_one "${CODEX_HOME:-$HOME/.codex}/skills" ;;
            agy)    install_one "$HOME/.gemini/config/skills" ;;
        esac
    done
fi

if [ -n "$bin" ]; then
    ln -sf "$first_dest/ct-test-plan/ct/tools/ct" "$bin/ct" && echo "ct launcher linked at $bin/ct" || exit 1
fi
