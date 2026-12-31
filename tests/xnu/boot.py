"""Build the open HackiOS console for ARM64. Test an unmodified published XNU boot."""
import argparse
import bz2
import hashlib
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time

TOP = Path(__file__).resolve().parents[2]
WORK = TOP / "work"
OUT = TOP / "out"
BASE = "https://raw.githubusercontent.com/"
LEGACY = BASE + "oosexgang/hxnu-mainline-kernel/4ab189db1dbee0cf6e80a45d64f8dd41b2608eb0/prebuilt/"
EDK = BASE + "qemu/qemu/v10.2.0/pc-bios/"
FILES = {
    "loader.efi": (LEGACY, "9749fa6ccaba925a585e72d586a4086150d39c67129d44bce8ae9badb2c895d1"),
    "mach.development.bcm2837": (LEGACY, "9239d4adb7a2c433d7ed5729b47b63acc5281af73d8a81640ef3c678c8afd26c"),
    "edk2-aarch64-code.fd.bz2": (EDK, "c023444108b7a132fdebf70c4765cd2dd9af2a9ff7d001a743aaabe87c20a458"),
    "edk2-arm-vars.fd.bz2": (EDK, "0011d83b5e67c691a58e3ae25a2e7fdf1d245a73d1b2b8bccb24af1a8c2e2523"),
}


def fetch(name):
    path = WORK / name
    url, expected = FILES[name]
    if not path.exists():
        stage = path.with_suffix(path.suffix + ".part")
        subprocess.run(["curl", "-fsSL", "--retry", "3", "--max-time", "180",
                        "-o", stage, url + name], check=True)
        stage.replace(path)
    if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
        raise ValueError("Checksum mismatch: " + name)
    return path


def prepare(src):
    root = WORK / "root"
    for subdir in ["sbin", "dev", "etc", "mnt", "tmp"]:
        (root / subdir).mkdir(exist_ok=True, parents=True)
    clang = shutil.which("clang")
    ld = shutil.which("lld")
    if not clang or not ld:
        raise RuntimeError("LLVM clang and lld are required")
    objects = []
    for source in sorted((src / "tools/qemu-init").glob("*.c")):
        obj = WORK / (source.stem + ".o")
        subprocess.run([clang, "-target", "arm64-apple-ios16.5", "-O2", "-ffreestanding",
                        "-fno-builtin", "-fno-stack-protector", "-c", source, "-o", obj], check=True)
        objects.append(obj)
    command = [ld, "-flavor", "darwin"]
    helptext = subprocess.check_output(command + ["--help-hidden"], text=True)
    flags = ["-no_fixup_chains"] if "-no_fixup_chains" in helptext else []
    program = WORK / "console.macho"
    subprocess.run(command + ["-arch", "arm64", "-platform_version", "ios", "16.5", "16.5",
                              "-e", "_start", "-no_adhoc_codesign", *flags, "-o", program, *objects], check=True)
    launchd = root / "sbin/launchd"
    subprocess.run([sys.executable, src / "makedefs/host/llvm/place-kernel.py", "--program",
                    program, launchd], check=True)
    (WORK / "permissions").write_bytes(b"100755\t0\t0\tsbin/launchd\n")
    subprocess.run([sys.executable, src / "tools/apfs/mkapfs.py", "-o", "root.apfs",
                    "Root=root,manifest=permissions"], cwd=WORK, check=True)
    esp = WORK / "esp/EFI/BOOT"
    esp.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(fetch("loader.efi"), esp / "BOOTAA64.EFI")
    for short, dest in [("aarch64-code", "code.fd"), ("arm-vars", "vars.fd")]:
        image = fetch("edk2-" + short + ".fd.bz2")
        (WORK / dest).write_bytes(bz2.decompress(image.read_bytes()))
    kernel = fetch("mach.development.bcm2837")
    entries = [(b"kernel", kernel.read_bytes()), (b"ramdisk", (WORK / "root.apfs").read_bytes()),
               (b"cmdline", b"-v cpus=1 rd=md0\0")]
    body = bytearray()
    for key, data in entries:
        body.extend(struct.pack("<16sII", key, len(data), 0) + data + bytes(-len(data) % 16))
    body.extend(bytes(24))
    (WORK / "payload.bin").write_bytes(struct.pack("<4sI", b"XNUP", len(body)) + body)
    (OUT / "console.txt").write_text(f"ARM64 objects compiled: {len(objects)}\n"
        f"Console SHA256: {hashlib.sha256(launchd.read_bytes()).hexdigest()}\n"
        f"Published kernel SHA256: {FILES[kernel.name][1]}\n", encoding="utf-8")


def test(exe):
    serial = WORK / "uart.log"
    serial.write_bytes(b"")
    cmd = [exe, "-M", "virt,gic-version=3", "-cpu", "cortex-a76", "-smp", "1", "-m", "4G",
           "-accel", "tcg,tb-size=96", "-nic", "none", "-no-reboot", "-display", "none",
           "-monitor", "none", "-serial", "file:uart.log",
           "-drive", "if=pflash,format=raw,readonly=on,file=code.fd",
           "-drive", "if=pflash,format=raw,file=vars.fd",
           "-drive", "file=fat:ro:esp,format=raw,readonly=on,if=virtio",
           "-device", "loader,file=payload.bin,addr=0xF0000000,force-raw=on"]
    checks = ["Darwin Kernel Version 22.5.0", "user space: /sbin/launchd, pid 1", "a shell on the console"]
    start = time.monotonic()
    proc = subprocess.Popen(cmd, cwd=WORK)
    try:
        while time.monotonic() - start < 150:
            log = serial.read_bytes().decode("utf-8", "replace")
            if proc.poll() is not None or "panic(cpu" in log:
                break
            if all(x in log for x in checks):
                result = "\n".join(x.strip() for x in log.splitlines() if any(c in x for c in checks))
                print(result)
                (OUT / "boot.txt").write_text(result + f"\nBoot took {time.monotonic()-start:.2f} s\n", encoding="utf-8")
                return
            time.sleep(1)
        print(log[-2400:])
        raise RuntimeError("Did not reach the HackiOS console")
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(8)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("phase", choices=["prepare", "test"])
    parser.add_argument("qemu", type=Path, nargs="?")
    parser.add_argument("--src", type=Path, default=WORK / "hackios")
    args = parser.parse_args()
    WORK.mkdir(exist_ok=True)
    OUT.mkdir(exist_ok=True)
    if args.phase == "prepare":
        prepare(args.src.resolve())
    elif args.qemu:
        test(args.qemu.resolve())
    else:
        parser.error("test needs the path to qemu-system-aarch64")
