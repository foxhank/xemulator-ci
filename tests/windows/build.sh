#!/usr/bin/env bash
set -euo pipefail
log="$PWD/out"
pkg-config --modversion libpng
rev=15fa01063cdf42b45aa45f2d96a8208c855b0494
git -c core.autocrlf=false clone --branch v0.6.1 --depth 1 https://github.com/atomsprout/vphone-windows.git work/vphone
cd work/vphone
test "$(git rev-parse HEAD)" = "$rev"
git -c core.autocrlf=false -c core.longpaths=true submodule update --init --depth 1 --jobs 3
git rev-parse HEAD > "$log/revisions.txt"
git submodule status >> "$log/revisions.txt"
export CARGO_BUILD_JOBS=4
export CARGO_PROFILE_RELEASE_DEBUG=0
export CARGO_NET_RETRY=4
bash build/build.sh --no-pgo
exe=_work/out/qemu-release/qemu-system-aarch64.exe
"$exe" --version | tee "$log/version.txt"
"$exe" -machine help > "$log/machines.txt"
grep -E '^virt[[:space:]]' "$log/machines.txt"
grep -i 'vresearch101' "$log/machines.txt"
sha256sum "$exe" > "$log/exe-sha256.txt"
