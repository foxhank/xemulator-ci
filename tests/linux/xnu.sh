#!/usr/bin/env bash
set -euo pipefail
mkdir -p out work
out="$PWD/out"
cd work
kernel_rev=94eea72791a46ef45beed8cf144c044858704dd1
headers_rev=87295f1333980f7d0d6f69a0c6ba57fa11fe5c6d

fetch() {
    local repo=$1 dest=$2 rev=$3
    git init -q "$dest"
    git -C "$dest" remote add origin "https://github.com/$repo.git"
    git -C "$dest" fetch --depth=1 --filter=blob:none origin "$rev"
}
fetch theos/sdks sdks "$headers_rev"
git -C sdks sparse-checkout set iPhoneOS16.5.sdk
git -C sdks checkout --detach "$headers_rev"
fetch oosexgang/hxnu-mainline-kernel kernel "$kernel_rev"
git -C kernel checkout --detach "$kernel_rev"
git -C kernel submodule update --init --depth 1 --jobs 3
export DARWIN_SDK="$PWD/sdks/iPhoneOS16.5.sdk" XNU_SRC="$PWD/xnu-12377-darwin"
export XNU_CLANG_DIR=/usr/lib/llvm-20/bin KCONFIG_FRAGMENTS=qemu TOOLCHAIN=llvm JOBS=4
export PATH="$XNU_CLANG_DIR:$PATH"
cd kernel
git rev-parse HEAD > "$out/revision.txt"
git submodule status >> "$out/revision.txt"
clang --version
qemu-system-aarch64 --version
if ! makedefs/build.sh -j4; then
    headers="$XNU_SRC-deps/exporthdrs.log"
    if [ -f "$headers" ]; then
        grep -iE 'error:|cannot find|not found|no such file|undefined reference' "$headers" | head -40 || true
        tail -60 "$headers"
    fi
    exit 1
fi
image="$XNU_SRC/BUILD/obj/mach.development.bcm2837"
test -s "$image"
sha256sum "$image" > "$out/kernel.txt"
# This test has no graphical console. AAVMF assigns ramfb a dynamic address
# which the upstream phone board probe misclassifies as generic mobile UEFI.
python3 - <<'PY'
from pathlib import Path

launcher = Path("tools/qemu-kernel.sh")
script = launcher.read_text()
device = "-device virtio-rng-pci -device ramfb"
if script.count(device) != 1:
    raise SystemExit("Review QEMU device selection")
launcher.write_text(script.replace(device, "-device virtio-rng-pci"))

board = Path("boot/loader/src/board_given.c")
source = board.read_text()
select = "platform_choose_early(uint64_t fb)\n{\n\tPLAT = &platform_qemu_virt;"
if source.count(select) != 1 or "virt,gic-version=" not in script:
    raise SystemExit("Review QEMU platform selection")
board.write_text(source.replace(select, select + "\n\treturn; /* CI uses QEMU virt only. */"))
PY
make loader
tools/qemu-root.sh ../console.apfs
if ! tools/qemu-kernel.sh --seconds 120 --no-devices --qemu '-nic none' --log "$out/serial.log" \
    --ramdisk ../console.apfs --boot-args rd=md0 --until 'a shell on the console' "$image"; then
    tail -50 "$out/serial.log" || true
    exit 1
fi
grep -aF 'Darwin Kernel Version 12377.121.6' "$out/serial.log" > "$out/boot.txt"
grep -aF 'user space: /sbin/launchd, pid 1,' "$out/serial.log" >> "$out/boot.txt"
grep -aF 'a shell on the console' "$out/serial.log" >> "$out/boot.txt"
cat "$out/boot.txt"
