#!/usr/bin/env python3
"""Opt-in no-SMC workaround for a disposable Anathema QEMU root.

Upstream discussion: https://github.com/summythq/anathema/pull/71
This does not change a physical disk or an already-built APFS image.
"""
import argparse
from pathlib import Path
import plistlib

LABEL = "com.apple.PerfPowerServices"
JOB = Path("System/Library/LaunchDaemons") / (LABEL + ".plist")


def change(root: Path, mode: str) -> str:
    root = root.resolve(strict=True)
    enabled = root / JOB
    disabled = enabled.with_suffix(".plist.off")
    if enabled.parent.resolve(strict=True) != enabled.parent:
        raise ValueError("LaunchDaemons must be inside the scratch root and not symlinked")
    if enabled.is_symlink() or disabled.is_symlink():
        raise ValueError("Refusing to change a symlink")
    if enabled.is_file() == disabled.is_file():
        raise ValueError("Expected exactly one enabled or disabled job file")
    source = enabled if enabled.is_file() else disabled
    if plistlib.loads(source.read_bytes()).get("Label") != LABEL:
        raise ValueError("Unexpected launchd job label")
    if mode == "check":
        return "enabled" if source == enabled else "disabled"
    target = disabled if mode == "disable" else enabled
    if source == target:
        return "already disabled" if mode == "disable" else "already enabled"
    if target.exists():
        raise ValueError("Destination already exists")
    source.rename(target)
    return "disabled" if mode == "disable" else "restored"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scratch_root", type=Path, help="disposable guest filesystem tree")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--disable", action="store_true", help="rename only the power service plist")
    mode.add_argument("--restore", action="store_true", help="restore the original job filename")
    args = parser.parse_args()
    try:
        print(change(args.scratch_root, "disable" if args.disable else "restore" if args.restore else "check"))
    except (OSError, ValueError, plistlib.InvalidFileException) as err:
        parser.exit(1, f"{err}\n")


if __name__ == "__main__":
    main()
