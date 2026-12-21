#!/usr/bin/env bash
set -euo pipefail
cd @BUILD_HOME@/zen-vk/metal/src/runtime
for f in queue.mm texture.mm; do
    [ -f "$f.before-perf" ] || cp -a "$f" "$f.before-perf"
done

python3 - <<'PY'
# 1. queue.mm: raise _submitQ and _doneQ to QOS_CLASS_USER_INTERACTIVE
p = "queue.mm"
s = open(p).read()
old = '\t\t_submitQ = dispatch_queue_create("net.summyt.anathema.metal.submit", DISPATCH_QUEUE_SERIAL);'
new = '\t\t_submitQ = dispatch_queue_create("net.summyt.anathema.metal.submit", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));'
if old in s:
    s = s.replace(old, new, 1)
    print("PATCHED queue.mm _submitQ -> QOS_CLASS_USER_INTERACTIVE")
else:
    print("queue.mm _submitQ already patched or anchor changed")

old2 = '\t\t_doneQ = dispatch_queue_create("net.summyt.anathema.metal.completed", DISPATCH_QUEUE_SERIAL);'
new2 = '\t\t_doneQ = dispatch_queue_create("net.summyt.anathema.metal.completed", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));'
if old2 in s:
    s = s.replace(old2, new2, 1)
    print("PATCHED queue.mm _doneQ -> QOS_CLASS_USER_INTERACTIVE")
open(p, "w").write(s)

# 2. texture.mm: pool/reuse readback buffers (max 2 buffers / 64 MiB) instead of pinning one 20 MiB BO per IOSurface forever
p = "texture.mm"
s = open(p).read()
if "gReadbackPool" not in s:
    pool_decl = """// Shared readback buffer pool: avoids pinning one 20 MiB BO per written IOSurface forever (512 MiB UMA).
static std::mutex gRbPoolLock;
static std::vector<AnaAlloc> gReadbackPool;
static uint64_t gRbPoolBytes = 0;
static constexpr size_t kRbPoolMaxCount = 2;
static constexpr uint64_t kRbPoolMaxBytes = 64ull << 20;

static bool rbPoolTake(AnaVk *vk, size_t need, AnaAlloc &out)
{
\t{
\t\tstd::lock_guard<std::mutex> g(gRbPoolLock);
\t\tfor (auto it = gReadbackPool.begin(); it != gReadbackPool.end(); ++it) {
\t\t\tif (it->size >= need) {
\t\t\t\tout = *it;
\t\t\t\tgRbPoolBytes -= out.size;
\t\t\t\tgReadbackPool.erase(it);
\t\t\t\treturn true;
\t\t\t}
\t\t}
\t}
\tif (!vk->alloc(need, true, out))
\t\treturn false;
\tvk->liveReadbacks++;
\tvk->readbackBytes += out.size;
\treturn true;
}

static void rbPoolPut(AnaVk *vk, AnaAlloc &rb)
{
\tif (!rb.buf)
\t\treturn;
\tbool keep = false;
\t{
\t\tstd::lock_guard<std::mutex> g(gRbPoolLock);
\t\tif (gReadbackPool.size() < kRbPoolMaxCount && gRbPoolBytes + rb.size <= kRbPoolMaxBytes) {
\t\t\tgReadbackPool.push_back(rb);
\t\t\tgRbPoolBytes += rb.size;
\t\t\tkeep = true;
\t\t}
\t}
\tif (!keep) {
\t\tvk->liveReadbacks--;
\t\tvk->readbackBytes -= rb.size;
\t\tvk->free(rb);
\t}
\trb = {};
}

"""
    anchor = "AnaImage::~AnaImage()"
    assert anchor in s, "AnaImage::~AnaImage not found"
    s = s.replace(anchor, pool_decl + anchor, 1)

    old_rb = """\t{
\t\tstd::lock_guard<std::mutex> g(im->surfaceLock);
\t\tif (!im->readback.buf) {
\t\t\tif (!vk->alloc(row * h, true, im->readback)) {
\t\t\t\tanaLog("IOSurface texture: no readback memory");
\t\t\t\treturn nil;
\t\t\t}
\t\t\tvk->liveReadbacks++;
\t\t\tvk->readbackBytes += im->readback.size;
\t\t}
\t}
\tVkBufferImageCopy c{};
\tc.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
\tc.imageExtent = {w, h, 1};
\tvk->vkCmdCopyImageToBuffer(cb, im->image, VK_IMAGE_LAYOUT_GENERAL, im->readback.buf, 1, &c);
\treturn ^{
\t\tstd::lock_guard<std::mutex> g(keep->surfaceLock);
\t\tuint64_t t0 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tIOSurfaceLock(keep->surface, 0, nullptr);
\t\tuint64_t t1 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tuint8_t *base = (uint8_t *)IOSurfaceGetBaseAddressOfPlane(keep->surface, keep->plane);
\t\tsize_t pitch = IOSurfaceGetBytesPerRowOfPlane(keep->surface, keep->plane);
\t\tif (base) {
\t\t\tif (pitch == row) {
\t\t\t\tmemcpy(base, keep->readback.map, row * h);
\t\t\t} else {
\t\t\t\tfor (uint32_t y = 0; y < h; y++)
\t\t\t\t\tmemcpy(base + y * pitch, (const uint8_t *)keep->readback.map + y * row, row);
\t\t\t}
\t\t}
\t\tuint64_t t2 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tIOSurfaceUnlock(keep->surface, 0, nullptr);
\t\tuint64_t t3 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tkeep->lastSeed = IOSurfaceGetSeed(keep->surface); // our own write: no upload next time"""

    new_rb = """\tAnaAlloc rb{};
\tif (!rbPoolTake(vk, row * h, rb)) {
\t\tanaLog("IOSurface texture: no readback memory");
\t\treturn nil;
\t}
\tVkBufferImageCopy c{};
\tc.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
\tc.imageExtent = {w, h, 1};
\tvk->vkCmdCopyImageToBuffer(cb, im->image, VK_IMAGE_LAYOUT_GENERAL, rb.buf, 1, &c);
\treturn ^{
\t\tAnaAlloc localRb = rb;
\t\tstd::lock_guard<std::mutex> g(keep->surfaceLock);
\t\tuint64_t t0 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tIOSurfaceLock(keep->surface, 0, nullptr);
\t\tuint64_t t1 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tuint8_t *base = (uint8_t *)IOSurfaceGetBaseAddressOfPlane(keep->surface, keep->plane);
\t\tsize_t pitch = IOSurfaceGetBytesPerRowOfPlane(keep->surface, keep->plane);
\t\tif (base) {
\t\t\tif (pitch == row) {
\t\t\t\tmemcpy(base, localRb.map, row * h);
\t\t\t} else {
\t\t\t\tfor (uint32_t y = 0; y < h; y++)
\t\t\t\t\tmemcpy(base + y * pitch, (const uint8_t *)localRb.map + y * row, row);
\t\t\t}
\t\t}
\t\tuint64_t t2 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tIOSurfaceUnlock(keep->surface, 0, nullptr);
\t\tuint64_t t3 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
\t\tkeep->lastSeed = IOSurfaceGetSeed(keep->surface); // our own write: no upload next time
\t\trbPoolPut(vk, localRb);"""
    assert old_rb in s, "readback block not found"
    s = s.replace(old_rb, new_rb, 1)
    open(p, "w").write(s)
    print("PATCHED texture.mm (readback pool, max 2 / 64 MiB)")
else:
    print("texture.mm already patched")
PY
grep -q '<vector>' texture.mm || sed -i '1i #include <vector>' texture.mm
