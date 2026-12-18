"""Inventory xHCI interrupt reporting metadata in a local ioreg -a snapshot."""
import argparse
import json
import plistlib
from pathlib import Path

LIMIT = 64 * 1024 * 1024


def inventory(roots):
    stack = list(reversed(roots))
    while stack:
        node = stack.pop()
        if not isinstance(node, dict):
            continue
        name = node.get("IORegistryEntryName", "")
        kind = node.get("IOObjectClass", "")
        if not isinstance(name, str) or not isinstance(kind, str):
            continue
        is_xhci = "xhci" in kind.lower() or name.lower().split("@", 1)[0] in {
            "xhci", "xhc", "xhc0", "xhc1", "xhc2", "xhc3"
        }
        dev_class = node.get("class-code")
        pci = (isinstance(dev_class, bytes)
                      and len(dev_class) >= 3 and dev_class[:3] == bytes.fromhex("30030c"))
        if is_xhci or pci:
            legend = node.get("IOReportLegend")
            channels = []
            if isinstance(legend, list):
                for group in legend:
                    if not isinstance(group, dict):
                        continue
                    group_name = group.get("IOReportGroupName", "")
                    entries = group.get("IOReportChannels", [])
                    if not isinstance(group_name, str) or not isinstance(entries, list):
                        continue
                    for entry in entries:
                        if (isinstance(entry, list) and len(entry) >= 3
                                and type(entry[0]) is int and isinstance(entry[2], str)
                                and "interrupt" in (group_name + " " + entry[2]).lower()):
                            channels.append({"id": entry[0], "name": entry[2]})
            yield {"service": name, "class": kind, "registry_id": node.get("IORegistryEntryID")
                   if type(node.get("IORegistryEntryID")) is int else None,
                   "reporter": "advertised" if channels else "not_advertised",
                   "channels": channels}
        children = node.get("IORegistryEntryChildren")
        if isinstance(children, list):
            stack.extend(reversed(children))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("snapshot", type=Path)
    args = p.parse_args()
    with args.snapshot.open("rb") as stream:
        raw = stream.read(LIMIT + 1)
    if len(raw) > LIMIT:
        p.error("snapshot exceeds safety limit")
    data = plistlib.loads(raw)
    if not isinstance(data, list):
        p.error("expected ioreg plist root array")
    print(json.dumps({"scope": "advertised channels only; no live counts",
                      "controllers": list(inventory(data))}, indent=2))


if __name__ == "__main__":
    main()
