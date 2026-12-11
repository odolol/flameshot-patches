#!/usr/bin/env bash
set -euo pipefail
[[ $# -ge 1 ]] || { echo "Usage: $0 SOURCE [BUILD_DIR] [-- CMAKE_OPTIONS...]" >&2; exit 2; }
src=$(realpath "$1"); shift
dir="${XDG_CACHE_HOME:-$HOME/.cache}/flameshot-patches/$(printf %s "$src" | sha256sum | cut -c1-16)"
if [[ $# -gt 0 && $1 != -- ]]; then dir=$1; shift; fi
if [[ ${1:-} == -- ]]; then shift; fi
dir=$(realpath -m "$dir")
[[ -f $src/src/tools/toolfactory.cpp && $dir != "$src" && $dir != "$src/"* ]] ||
    { echo "Expected Flameshot source and external build directory" >&2; exit 1; }
if [[ -f $dir/CMakeCache.txt ]]; then
    grep -Fxq "CMAKE_HOME_DIRECTORY:INTERNAL=$src" "$dir/CMakeCache.txt" ||
        { echo "Build directory belongs to a different source" >&2; exit 1; }
elif [[ -d $dir && -n $(ls -A "$dir") ]]; then
    echo "Refusing non-empty directory without a CMake cache" >&2; exit 1
fi
for arg in "$@"; do
    [[ $arg == -D* ]] || { echo "Expected -D CMake options" >&2; exit 2; }
done
# Upstream asks git for HEAD during configure, relative to the caller's cwd.
cd -- "$src"
cmake -S "$src" -B "$dir" -DCMAKE_BUILD_TYPE=Release "$@"
cmake --build "$dir" --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-$(nproc)}"
echo "Executable: $dir/src/flameshot"
