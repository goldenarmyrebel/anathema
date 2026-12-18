# AnathemaRadeon (Radeon 880M/890M core driver, not yet run on this laptop)

Imported unchanged except for three edits, from https://github.com/Shrewdzl/strix-point-radeon-macos (`kernel/PhxBringup`,
`common/include`), commit e1eabe5, under its MIT option (`LICENSE.MIT`, copyright luuumi-dev and the nullarc contributors;
`PhxNativeABI.h` follows Cobalt64's BSD-3-Clause layouts, see its header). Not imported: `PhxAccel` and `NVMTLDriver`
(PolyForm Noncommercial).

Edits: (1) `start()` returns at once unless boot-arg `anradeon=1`; (2) bundle identifier `net.summyt.anathema.radeon`;
(3) `build.sh` here replaces the upstream one (same flags, portable toolchain).

Needs the AMD firmware (`linux-firmware` tag 20260916, SHA-256 pinned in the upstream `scripts/fetch-amdgpu-fw.sh`) and the
userspace tools (`mesboot`, `fwplan`, `phxctl`) to do anything beyond publishing the service. It has been verified upstream on
a different Strix Point laptop only. Run the read-only AnathemaRadeonProbe first. Host check:
`tools/m27/r273/radeon/phx_link_check.sh`.
