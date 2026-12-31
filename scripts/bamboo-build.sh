#!/usr/bin/env bash
# The Bamboo plan's build (bamboo-specs/bamboo.yml). Needs a Linux agent.
#   scripts/bamboo-build.sh                    firmwares, Linux and Windows packages, then the tests
#   scripts/bamboo-build.sh firmware [BOARD..] only the Doorman dongle firmware (every board, or those named)
# Output: dist/openhouse-linux-x64.tar.gz, dist/openhouse-windows-x64.zip and test-results.xml,
# or dist/dongle/<board>.zip. Always unsigned test builds.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-all}
[[ $# -eq 0 ]] || shift

need() {
  local missing=()
  for tool in "$@"; do command -v "$tool" > /dev/null || missing+=("$tool"); done
  [[ ${#missing[@]} -eq 0 ]] || { echo "Missing on this agent: ${missing[*]}" >&2; exit 1; }
}

jobs=${VCPKG_MAX_CONCURRENCY:-$(nproc)}
case "$mode" in
  firmware)
    need arm-none-eabi-gcc cc make python3
    boards="$*"
    make -s -j"$jobs" -C doorman/dongle-fw DONGLES="$boards"
    rm -rf dist/dongle
    mkdir -p dist/dongle
    if [[ -z "$boards" ]]; then cp doorman/dongle-fw/build/zips/*.zip dist/dongle/
    else for b in $boards; do cp "doorman/dongle-fw/build/zips/$b.zip" dist/dongle/; done; fi
    ls -l dist/dongle
    ;;
  all)
    need arm-none-eabi-gcc x86_64-w64-mingw32-g++ g++ make cmake ctest ninja git curl zip unzip tar pkg-config patchelf python3
    # The tests are built for AVX2: without it they'd crash after the whole build.
    grep -qw avx2 /proc/cpuinfo || { echo "This agent's CPU has no AVX2, which the tests need" >&2; exit 1; }
    export VCPKG_MAX_CONCURRENCY="$jobs"
    rm -f test-results.xml
    git submodule update --init
    scripts/build-all.sh
    ctest --test-dir build-release --output-on-failure --output-junit "$PWD/test-results.xml"
    ;;
  *) echo "usage: $0 [all | firmware [BOARD...]]" >&2; exit 2 ;;
esac
