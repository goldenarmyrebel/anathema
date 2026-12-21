#!/bin/bash
set -euo pipefail
VCN=@BUILD_HOME@/zen-gmc/vcn-ib
RADEON=@BUILD_HOME@/zen-gmc/repo-stick/tools/m27/kext/AnathemaRadeon
LIBDRM_INC=@BUILD_HOME@/zen-vk/src/libdrm-2.4.134/include/drm
SDK=@BUILD_HOME@/zen-vk/sdk/MacOSX.sdk
OUT_WIN=@EVIDENCE@

python3 - <<'PY'
p = "@BUILD_HOME@/zen-gmc/vcn-ib/vcn_dec_probe.c"
s = open(p).read()
if "DRM_IOCTL_AMDGPU_BO_LIST" not in s:
    s = s.replace(
        "#define DRM_IOCTL_GEM_CLOSE         DRM_IOW(0x09, struct drm_gem_close)",
        "#define DRM_IOCTL_AMDGPU_BO_LIST    DRM_IOWR(DRM_COMMAND_BASE + DRM_AMDGPU_BO_LIST, union drm_amdgpu_bo_list)\n"
        "#define DRM_IOCTL_GEM_CLOSE         DRM_IOW(0x09, struct drm_gem_close)",
        1,
    )
old_sig = "static int submit_and_wait(int fd, uint32_t ctx_id, uint64_t ib_va, uint32_t ib_dwords, const char *label)"
new_sig = """static uint32_t bo_list_create(int fd, const struct vcn_bo *bos, uint32_t nbos)
{
\tstruct drm_amdgpu_bo_list_entry entries[8];
\tfor (uint32_t i = 0; i < nbos; i++) {
\t\tentries[i].bo_handle = bos[i].handle;
\t\tentries[i].bo_priority = 0;
\t}
\tunion drm_amdgpu_bo_list bl;
\tmemset(&bl, 0, sizeof bl);
\tbl.in.operation = AMDGPU_BO_LIST_OP_CREATE;
\tbl.in.bo_number = nbos;
\tbl.in.bo_info_size = sizeof(struct drm_amdgpu_bo_list_entry);
\tbl.in.bo_info_ptr = (uint64_t)(uintptr_t)entries;
\tif (andrm_ioctl(fd, DRM_IOCTL_AMDGPU_BO_LIST, &bl) != 0) {
\t\tfprintf(stderr, "BO_LIST_CREATE failed: errno=%d (%s)\\n", errno, strerror(errno));
\t\treturn 0;
\t}
\treturn bl.out.list_handle;
}

static void bo_list_destroy(int fd, uint32_t list_handle)
{
\tif (!list_handle)
\t\treturn;
\tunion drm_amdgpu_bo_list bl;
\tmemset(&bl, 0, sizeof bl);
\tbl.in.operation = AMDGPU_BO_LIST_OP_DESTROY;
\tbl.in.list_handle = list_handle;
\t(void)andrm_ioctl(fd, DRM_IOCTL_AMDGPU_BO_LIST, &bl);
}

static int submit_and_wait(int fd, uint32_t ctx_id, uint32_t bo_list_handle, uint64_t ib_va, uint32_t ib_dwords, const char *label)"""
if old_sig in s:
    s = s.replace(old_sig, new_sig, 1)
    s = s.replace(
        "\tcs.in.ctx_id = ctx_id;\n\tcs.in.num_chunks = 1;",
        "\tcs.in.ctx_id = ctx_id;\n\tcs.in.bo_list_handle = bo_list_handle;\n\tcs.in.num_chunks = 1;",
        1,
    )
    s = s.replace(
        "\tif (submit_and_wait(fd, ctx_id, bo_ib.va, dw, \"VCN CREATE\") != 0)",
        "\tstruct vcn_bo all_bos[4] = { bo_msg, bo_ctx, bo_fb, bo_ib };\n"
        "\tuint32_t bo_list = bo_list_create(fd, all_bos, 4);\n"
        "\tif (!bo_list) goto out;\n"
        "\tprintf(\"created bo_list_handle=%u (4 BOs)\\n\", bo_list);\n"
        "\tif (submit_and_wait(fd, ctx_id, bo_list, bo_ib.va, dw, \"VCN CREATE\") != 0)",
        1,
    )
    s = s.replace(
        "\tif (submit_and_wait(fd, ctx_id, bo_ib.va, ddw, \"VCN DESTROY\") != 0)",
        "\tif (submit_and_wait(fd, ctx_id, bo_list, bo_ib.va, ddw, \"VCN DESTROY\") != 0)",
        1,
    )
    s = s.replace(
        "out:\n\tbo_free(fd, &bo_ib);",
        "out:\n\tbo_list_destroy(fd, bo_list);\n\tbo_free(fd, &bo_ib);",
        1,
    )
    # Move bo_list declaration above first goto out
    s = s.replace(
        "\tstruct vcn_bo bo_msg, bo_ctx, bo_fb, bo_ib;\n\tint rc = 1;",
        "\tstruct vcn_bo bo_msg = {0}, bo_ctx = {0}, bo_fb = {0}, bo_ib = {0};\n\tuint32_t bo_list = 0;\n\tint rc = 1;",
        1,
    )
    s = s.replace("\tuint32_t bo_list = bo_list_create(fd, all_bos, 4);", "\tbo_list = bo_list_create(fd, all_bos, 4);", 1)
    open(p, "w").write(s)
    print("PATCHED vcn_dec_probe.c with DRM_IOCTL_AMDGPU_BO_LIST (4 BOs)")
else:
    print("ALREADY PATCHED vcn_dec_probe.c")
PY

echo "=== 1. Host test (--dry-run) ==="
cc -std=c11 -O2 -Wall -Wextra -Werror "$VCN/vcn_dec_probe.c" -o "$VCN/vcn_dec_probe"
"$VCN/vcn_dec_probe" --dry-run

echo "=== 2. Cross-compile macOS x86_64 ==="
PATH=/usr/lib/llvm-22/bin:$PATH clang \
    -target x86_64-apple-macos13 -isysroot "$SDK" -fuse-ld=lld \
    -O2 -Wall -Wextra \
    -I "$VCN" -I "$RADEON/user" -I "$LIBDRM_INC" \
    "$VCN/vcn_dec_probe.c" \
    "$RADEON/user/andrm.c" "$RADEON/user/andrm_iokit.c" \
    -framework IOKit -framework CoreFoundation \
    -o "$VCN/vcn_dec_probe-macos"
cp -f "$VCN/vcn_dec_probe-macos" "$OUT_WIN/vcn_dec_probe-macos"
sha256sum "$OUT_WIN/vcn_dec_probe-macos"
file "$OUT_WIN/vcn_dec_probe-macos"
