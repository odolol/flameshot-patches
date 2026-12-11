#!/usr/bin/env bash
set -euo pipefail
die() { echo "$*" >&2; exit 1; }
[[ $# -ge 1 && $# -le 2 ]] || die "Usage: $0 SOURCE [PATCH-FILENAME]"
here=$(dirname "$(realpath "$0")")
name=${2:-0001-smart-erase.patch}
[[ $name == "${name##*/}" && $name == *.patch ]] || die "Expected a filename from patches/"
patch=$here/patches/$name
[[ -f $patch ]] || die "Missing $patch"
cd -- "$1"
[[ $(pwd -P) == "$(git rev-parse --show-toplevel)" && -f src/tools/toolfactory.cpp ]] ||
    die "Expected a Flameshot Git worktree root"

if [[ $name == 0001-smart-erase.patch ]]; then
    # Match declarations, not line numbers. Accept our own entries on re-run.
    python3 - <<'PY'
from pathlib import Path
import re
checks = [
    ("src/tools/capturetool.h", r"\b(TYPE_\w+)\s*=\s*25\b"),
    ("src/widgets/capture/capturetoolbutton.cpp", r"\{\s*CaptureTool::(TYPE_\w+)\s*,\s*11\s*\}"),
    ("src/utils/confighandler.cpp", r'SHORTCUT\(\s*"([^"]+)"\s*,\s*"[wW]"\s*\)'),
]
for path, pattern in checks:
    for owner in re.findall(pattern, Path(path).read_text()):
        if owner != "TYPE_SMART_ERASE":
            raise SystemExit(f"Smart Erase registration collision in {path}: {owner}")
PY
fi

forward=false
reverse=false
git apply --check "$patch" 2>/dev/null && forward=true
git apply --check --reverse "$patch" 2>/dev/null && reverse=true
if $reverse && ! $forward; then echo "Already applied: $name"; exit 0; fi
if ! $forward; then git apply --check "$patch"; exit 1; fi
! $reverse || die "Ambiguous patch state"

# NUL delimiters preserve whitespace in target paths. Only additions and
# ordinary edits are supported; decline renames rather than guess their paths.
stats=$(mktemp)
trap 'rm -f -- "$stats"' EXIT
git apply --numstat -z "$patch" > "$stats"
while IFS= read -r -d '' record; do
    path=${record#*$'\t'}; path=${path#*$'\t'}
    [[ -n $path ]] || die "Renames require manual review"
    if git ls-files --error-unmatch -- "$path" >/dev/null 2>&1; then
        git diff --quiet HEAD -- "$path" && git diff --cached --quiet HEAD -- "$path" ||
            die "Local changes: $path"
    else
        [[ ! -e $path && ! -L $path ]] || die "Local file: $path"
        git diff --cached --quiet HEAD -- "$path" || die "Staged deletion: $path"
    fi
done < "$stats"
git apply "$patch"
echo "Applied $name to $(git rev-parse HEAD)"
