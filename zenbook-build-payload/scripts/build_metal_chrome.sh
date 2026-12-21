#!/usr/bin/env bash
set -euo pipefail
M=@BUILD_HOME@/zen-vk/metal
export PATH="/usr/lib/llvm-22/bin:$M/bin:@BUILD_HOME@/zen-vk/bin:$PATH"
LLVM_MACOS=@BUILD_HOME@/zen-vk/metal/pfx
cp -a "$M/out-fast/AnathemaMetal.bundle/Contents/Frameworks/libanametal.dylib" "$M/backup-pre-fast/libanametal.dylib.450bd092" 2>/dev/null || true

SDK=@BUILD_HOME@/zen-vk/sdk/MacOSX.sdk \
LLVM_MACOS="$LLVM_MACOS" \
VULKAN_HEADERS=@BUILD_HOME@/zen-vk/src/Vulkan-Headers-1.4.363/include \
SPIRV_HEADERS=@BUILD_HOME@/zen-vk/metal/out/SPIRV-Headers-vulkan-sdk-1.4.335.0/include \
LLVM_LICENSE=@BUILD_HOME@/zen-vk/llvm/src/llvm-project-23.1.5.src/llvm/LICENSE.TXT \
OUT="$M/out" \
bash "$M/src/build-macos.sh" > "$M/chrome-metal-build.log" 2>&1

NEW="$M/out/AnathemaMetal.bundle/Contents/Frameworks/libanametal.dylib"
echo "BUILD OK"
ls -la "$NEW"
sha256sum "$NEW"
strings "$NEW" | grep -m 5 'air.get_num_samples' || true
