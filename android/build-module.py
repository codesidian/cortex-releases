#!/usr/bin/env python3
"""
Build the cortex-agent Magisk module zip from this directory and a built
aarch64 binary:

    python3 android/build-module.py <cortex-agent-aarch64-binary> <version> <out.zip>

The zip is reproducible (fixed timestamps and order), so the same binary and
scripts always give the same SHA-256. The release workflow lists it in the
signed manifest.json under installers["android-magisk.zip"].
"""
import os
import re
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = [
    "META-INF/com/google/android/update-binary",
    "META-INF/com/google/android/updater-script",
    "module.prop",
    "customize.sh",
    "service.sh",
    "uninstall.sh",
    "system/etc/resolv.conf",
]
EPOCH = (2020, 1, 1, 0, 0, 0)


def add(z, name, data, mode):
    info = zipfile.ZipInfo(name, EPOCH)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = (0o100000 | mode) << 16
    z.writestr(info, data)


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    binary, version, out = sys.argv[1:]
    m = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)(?:-[0-9A-Za-z.-]+)?", version)
    if not m:
        sys.exit(f"bad version {version!r}")
    major, minor, patch = (int(x) for x in m.groups())
    code = major * 1_000_000 + minor * 1_000 + patch
    with open(binary, "rb") as f:
        elf = f.read()
    # ELF, 64-bit, little endian, e_machine 183 (AArch64)
    if elf[:4] != b"\x7fELF" or elf[4] != 2 or int.from_bytes(elf[18:20], "little") != 183:
        sys.exit(f"{binary} is not an aarch64 ELF binary")
    with zipfile.ZipFile(out, "w") as z:
        for name in FILES:
            with open(os.path.join(HERE, name), "rb") as f:
                data = f.read()
            if name == "module.prop":
                data = data.replace(b"@VERSION@", f"v{version}".encode()).replace(
                    b"@VERSION_CODE@", str(code).encode()
                )
            add(z, name, data, 0o755 if name.endswith((".sh", "update-binary")) else 0o644)
        add(z, "cortex-agent", elf, 0o755)
    print(out)


if __name__ == "__main__":
    main()
