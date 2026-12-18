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
    PatchAccess access=PatchAccess::Acquired;
    unsigned acquisitions=0, releases=0;
    bool failRelease=false, failFinish=false, failBegin=false;
    PatchAccess acquirePatch() {
        assert(++acquisitions==1);
        if (access==PatchAccess::AlreadyInstalled) patched=true;
        return access;
    }
    bool releasePatch() {
        assert(access==PatchAccess::Acquired && ++releases==1);
        return !failRelease;
    }
    bool begin(bool isPatch, unsigned target, unsigned length, unsigned mode) {
        assert(isPatch != patched && !left && target && length && (mode >> 31));
        assert(isPatch ? !releases : releases==(access==PatchAccess::Acquired));
        if (failBegin) return false;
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
    bool finishPatch() { assert(!left && regions==2); patched=true; return !failFinish; }
    bool start(unsigned entry, bool overrideAddress) {
        started=true;
        return patched && !left && overrideAddress && entry==9490432 &&
               (access==PatchAccess::AlreadyInstalled ? regions==4 && total==1087744 :
                                                       regions==6 && total==1275712);
    }
};
int main() {
    loadpatch(); loadram(); Sink s;
    assert(startup(patch,ram,s).transfer.step==DownloadStep::Complete && s.releases==1);
    Sink installed, busy, release, finish, begin, invalid;
    installed.access=PatchAccess::AlreadyInstalled;
    assert(startup(patch,ram,installed).transfer.step==DownloadStep::Complete);
    assert(!installed.releases && installed.started);
    busy.access=PatchAccess::Unavailable;
    assert(startup(patch,ram,busy).transfer.step==DownloadStep::AcquirePatch);
    assert(!busy.releases && !busy.regions && !busy.started);
    release.failRelease=true;
    assert(startup(patch,ram,release).transfer.step==DownloadStep::ReleasePatch);
    assert(!release.started && release.regions==2 && release.releases==1);
    finish.failFinish=true;
    assert(startup(patch,ram,finish).transfer.step==DownloadStep::FinishPatch);
    assert(finish.releases==1 && !finish.started);
    begin.failBegin=true;
    assert(startup(patch,ram,begin).transfer.step==DownloadStep::Begin);
    assert(begin.releases==1 && !begin.started);
    assert(startup(patch,Image{},invalid).transfer.step==DownloadStep::Validate);
    assert(!invalid.acquisitions);
    assert(s.started && s.chunks==314);
    for (unsigned i=1; i<=s.chunks; ++i) {
        Sink failing;
        failing.reject=i;
        const auto attempt=startup(patch,ram,failing);
        const auto result=attempt.transfer;
        assert(!attempt.releaseFailed && failing.releases==1);
        assert(result.step==DownloadStep::Scatter && !failing.started);
        assert(failing.chunks==i && result.patch==!failing.patched);
        assert(result.region==failing.region && result.offset==failing.offset);
    }
    Sink both;
    both.failRelease=true; both.reject=2;
    auto failure=startup(patch,ram,both);
    assert(failure.releaseFailed && failure.transfer.step==DownloadStep::Scatter);
    assert(both.releases==1 && !both.started);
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
