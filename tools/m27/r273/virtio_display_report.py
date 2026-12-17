"""Distinguish VGA fallback, service attachment and observed virtio GPU traffic."""
import argparse
import json
import re
from collections import Counter
from pathlib import Path


def report(pci, serial, trace):
    devices = [dev for bus in pci["return"] for dev in bus["devices"]]
    virtio = [dev for dev in devices if dev["id"]["vendor"] == 0x1af4 and dev["id"]["device"] == 0x1050]
    counts = Counter(re.findall(r"\bvirtio_gpu_cmd_(\w+)", trace))
    return {
        "virtio_pci_devices": len(virtio),
        "virtio_classes": [hex(dev["class_info"]["class"]) for dev in virtio],
        "standard_vga": any(d["id"]["vendor"] == 0x1234 and d["id"]["device"] == 0x1111 for d in devices),
        "trace_observed": "virtio_gpu_" in trace,
        "guest_framebuffer": "AnathemaFB: started:" in serial,
        "guest_graphics_service": "IOGraphicsAccelerator2::start -> 1" in serial,
        "guest_display_pipe": bool(re.search(r"anathema-dp: init\(.*?\) -> 1", serial)),
        "guest_scanout_statistics": serial.count("anathema-dp: scanout:"),
        "virgl_feature_samples": [int(x) for x in re.findall(r"virtio_gpu_features virgl ([01])\b", trace)],
        "commands": dict(counts),
        "control_errors": dict(Counter(re.findall(
            r"virtio_gpu_virgl_process_cmd: ctrl (0x[\da-f]+, error 0x[\da-f]+)", trace))),
        "context_submissions": counts["ctx_submit"],
        "fence_responses": trace.count("virtio_gpu_fence_resp"),
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("run", type=Path)
    root = cli.parse_args().run
    print(json.dumps(report(json.loads((root / "pci.json").read_text()),
                            (root / "serial-0.log").read_text(errors="replace"),
                            (root / "qemu-0.log").read_text(errors="replace")), indent=2))
