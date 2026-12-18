"""Summarize local Windows QEMU profile logs without exposing local launch paths."""

import argparse
import json
import pathlib
import statistics
import sys


def read_profile(path):
    with path.open(encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            try:
                yield json.loads(line)
            except json.JSONDecodeError:
                # A still-running writer can leave an incomplete last row.
                if line.endswith("\n"):
                    raise ValueError(f"invalid profile JSON at line {number}") from None
                return


def summarize(rows):
    result = {"storage": None, "milestones_s": {},
              "frame_times_s": {}, "finder_key_accepted": False,
              "exit_code": None, "full_window_captured": False}
    host = []
    for row in rows:
        event, seconds = row["event"], row["elapsed_s"]
        if event == "launch":
            result["storage"] = row["storage"]
        elif event in {"root", "launchd", "loginwindow", "panic"}:
            result["milestones_s"].setdefault(event, seconds)
        elif event == "frame" and "return" in row["reply"]:
            result["frame_times_s"][str(row["mark"])] = seconds
        elif event == "finder_input":
            result["finder_key_accepted"] = "return" in row["reply"]
        elif event == "host_sample" and "host_cpu_s" in row:
            host.append((seconds, row["host_cpu_s"]))
        elif event == "exit":
            result["exit_code"] = row["code"]
            result["ended_s"] = seconds
        elif event == "block_sample":
            node = next((n for n in row["nodes"] if n.get("node-name") == "guest"), None)
            if node is not None:
                stat = node["stats"]
                result["guest_block_last"] = {
                    "mark_s": row["mark"],
                    **{k: stat[k] for k in ("rd_bytes","wr_bytes","rd_operations","wr_operations",
                                            "rd_total_time_ns","wr_total_time_ns") if k in stat}
                }
    result["full_window_captured"] = "280" in result["frame_times_s"] and result["exit_code"] == 0
    # CPU seconds per wall second; 1.0 means the equivalent of one busy logical CPU.
    late = [(t,cpu) for t,cpu in host if t >= 210]
    if len(late) >= 2 and late[-1][0] > late[0][0]:
        result["late_host_cpu_core_equiv"] = round(
            (late[-1][1] - late[0][1])/(late[-1][0] - late[0][0]), 3)
    return result


def compare(results):
    comparison = {}
    for storage in ("usb", "nvme"):
        trials = [r for r in results if r["storage"] == storage]
        if not trials:
            continue
        group = {"trials": len(trials),
                 "full_window_captures": sum(r["full_window_captured"] for r in trials)}
        for stage in ("root", "launchd", "loginwindow"):
            observed = [r["milestones_s"][stage] for r in trials if stage in r["milestones_s"]]
            group[stage] = {"observed": len(observed), "missing": len(trials) - len(observed),
                            "median_observed_s": round(statistics.median(observed), 3) if observed else None}
        comparison[storage] = group
    return comparison


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profiles", nargs="+", type=pathlib.Path)
    args = parser.parse_args()
    results = [summarize(read_profile(p)) for p in args.profiles]
    json.dump({"runs": results, "by_storage": compare(results),
               "desktop_and_finder": "Inspect frames; key acknowledgment is not Finder success."},
              sys.stdout, indent=2)
    print()


if __name__ == "__main__":
    main()
