#!/usr/bin/env bash
set -euo pipefail
F=@BUILD_HOME@/zen-vk/metal/src/runtime/vk.mm
[ -f "$F.before-gtt" ] || cp -a "$F" "$F.before-gtt"
python3 - <<'PY'
p = "@BUILD_HOME@/zen-vk/metal/src/runtime/vk.mm"
s = open(p).read()
old = "\t\tif (f & VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT)\n\t\t\theapBytes = std::max<uint64_t>(heapBytes, memProps.memoryHeaps[memProps.memoryTypes[i].heapIndex].size);"
new = "\t\tif ((f & VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT) || (hv && props.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU))\n\t\t\theapBytes = std::max<uint64_t>(heapBytes, memProps.memoryHeaps[memProps.memoryTypes[i].heapIndex].size);"
assert old in s, "heapBytes anchor not found"
s = s.replace(old, new, 1)
open(p, "w").write(s)
print("PATCHED vk.mm: integrated GPU heapBytes includes GTT unified memory heap!")
PY
