"""Replay hash-pinned firmware through the C++ transfer planner. No device access."""
import argparse
import subprocess
import tempfile
from pathlib import Path
from mt7925_preflight import FIRMWARE, preflight


def check(directory, compiler):
    includes = Path(__file__).resolve().parents[2] / "kext" / "AnathemaWiFi"
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for name, size, _ in FIRMWARE:
            with (directory / name).open("rb") as f:
                (root / name).write_bytes(f.read(size + 1))
        plan = preflight(root)
        tables = []
        for label, (name, size, _) in zip(("patch", "ram"), FIRMWARE):
            rows = plan[name]
            entries = ",".join("{%du,%du,%du,%du}" %
                               (r["offset"], r["length"], r["target"], r["flags"]) for r in rows)
            tables.append(f'const Region {label}Rows[] = {{{entries}}};')
            tables.append(f'unsigned char {label}Bytes[{size}];')
            tables.append(f'const Image {label} = {{{label}Bytes,{size},{label}Rows,{len(rows)}}};')
            tables.append(f'void load{label}() {{ std::ifstream f("{name}", std::ios::binary);'
                          f' assert(f.read((char*){label}Bytes, {size})); }}')
        source = r"""
#include <cassert>
#include <cstdio>
#include <fstream>
#include "mt7925_download.h"
using namespace mt7925;
""" + "\n".join(tables) + r"""
struct Sink {
    unsigned regions=0, chunks=0, total=0, left=0;
    const unsigned char *next=nullptr;
    unsigned reject=0, region=0, offset=0;
    bool patched=false, started=false;
    bool begin(bool isPatch, unsigned target, unsigned length, unsigned mode) {
        assert(isPatch != patched && !left && target && length && (mode >> 31));
        const Image &img = isPatch ? patch : ram;
        for (unsigned i=0;i<img.count;i++) {
            auto &r=img.regions[i];
            if (r.target==target && r.length==length) {
                region=i; offset=0;
                next=img.bytes+r.offset; left=length; regions++; return true;
            }
        }
        return false;
    }
    bool scatter(const unsigned char *p, unsigned n) {
        assert(p==next && n && n<=4096 && n<=left);
        if (++chunks==reject) return false;
        next+=n; left-=n; total+=n; offset+=n; return true;
    }
    bool finishPatch() { assert(!left && regions==2); patched=true; return true; }
    bool start(unsigned entry, bool overrideAddress) {
        started=true;
        return patched && !left && overrideAddress && entry==9490432 &&
               regions==6 && total==1275712;
    }
};
int main() {
    loadpatch(); loadram(); Sink s;
    assert(download(patch,ram,s));
    assert(s.started && s.chunks==314);
    for (unsigned i=1; i<=s.chunks; ++i) {
        Sink failing;
        failing.reject=i;
        const auto result=downloadDetailed(patch,ram,failing);
        assert(result.step==DownloadStep::Scatter && !failing.started);
        assert(failing.chunks==i && result.patch==!failing.patched);
        assert(result.region==failing.region && result.offset==failing.offset);
    }
    printf("Verified stop and error location at all %u chunk boundaries\n",s.chunks);
    printf("Offline transfer verified: %u regions, %u chunks, %u bytes\n",s.regions,s.chunks,s.total);
}
"""
        (root / "check.cpp").write_text(source, encoding="utf-8")
        subprocess.run([compiler, "-std=c++17", "-Wall", "-Wextra", "-Werror",
                        "-I", str(includes), "check.cpp", "-o", "check"], cwd=root, check=True)
        subprocess.run([str(root / "check")], cwd=root, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--compiler", default="c++")
    args = parser.parse_args()
    check(args.directory, args.compiler)
