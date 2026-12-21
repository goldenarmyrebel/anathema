#!/usr/bin/env bash
set -euo pipefail
F=@BUILD_HOME@/zen-vk/metal/src/air2spv/air_intrinsics.cpp
[ -f "$F.before-getnumsamples" ] || cp -a "$F" "$F.before-getnumsamples"
python3 - <<'EOF'
p = "@BUILD_HOME@/zen-vk/metal/src/air2spv/air_intrinsics.cpp"
s = open(p).read()
needle = "\tif (isTextureCall(full))\n\t\treturn textureCall(ci, full); // textures.cpp\n"
add = (
    "\tif (full == \"air.get_num_samples.i32\" || full == \"air.get_num_samples.u32\")\n"
    "\t\treturn iconst(*this, t, 1); // fragment built-in get_num_samples() (non-MSAA path)\n"
)
assert needle in s, "needle not found"
if add not in s:
    s = s.replace(needle, needle + add, 1)
    open(p, "w").write(s)
    print("PATCHED air_intrinsics.cpp")
else:
    print("already patched")
EOF
ls -la @BUILD_HOME@/zen-vk/metal/
