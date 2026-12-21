#!/usr/bin/env bash
set -euo pipefail
cd @BUILD_HOME@/zen-vk/metal/src
python3 - <<'PY'
p = "runtime/texture.mm"
s = open(p).read()

# Merge Hunk #1: RecImage pool above AnaImage::~AnaImage()
h1_old = """AnaImage::~AnaImage()
{
\tAnaVk *vk = AnaVk::get();
\tif (bytes) {
\t\tvk->liveImages--;
\t\tvk->imageBytes -= bytes;
\t}
\tif (readback.buf) {
\t\tvk->liveReadbacks--;
\t\tvk->readbackBytes -= readback.size;
\t\tvk->free(readback);
\t}
\tif (image) vk->vkDestroyImage(vk->dev, image, nullptr);"""
h1_new = """// linear textures over a buffer come and go with their buffers (PR #405)
struct RecImage {
\tVkImage image;
\tVkDeviceMemory mem;
\tuint64_t bytes;
};
using RecKey = std::tuple<int, uint32_t, uint32_t, uint32_t, uint32_t>;
static std::mutex gRecImagesLock;
static std::multimap<RecKey, RecImage> gRecImages;
static uint64_t gRecImageBytes;
static constexpr uint64_t kRecImageMax = 128ull << 20;
static std::atomic<uint32_t> gRecImageMade{0}, gRecImageReused{0};

static RecKey recKey(const AnaImage *im)
{
\treturn {(int)im->vkFormat, im->usage, im->createFlags, im->extent.width, im->extent.height};
}

AnaImage::~AnaImage()
{
\tAnaVk *vk = AnaVk::get();
\tif (bytes) {
\t\tvk->liveImages--;
\t\tvk->imageBytes -= bytes;
\t}
\tif (readback.buf) {
\t\tvk->liveReadbacks--;
\t\tvk->readbackBytes -= readback.size;
\t\tvk->free(readback);
\t}
\tif (recycle && image && mem && !surface) {
\t\tstd::lock_guard<std::mutex> g(gRecImagesLock);
\t\tif (gRecImageBytes + bytes <= kRecImageMax) {
\t\t\tgRecImages.insert({recKey(this), {image, mem, bytes}});
\t\t\tgRecImageBytes += bytes;
\t\t\timage = VK_NULL_HANDLE;
\t\t\tmem = VK_NULL_HANDLE;
\t\t}
\t}
\tif (image) vk->vkDestroyImage(vk->dev, image, nullptr);"""
assert h1_old in s, "h1_old not found"
s = s.replace(h1_old, h1_new, 1)

# Merge Hunk #4: reuse pooled VkImage for _linearInit && !surf
h4_old = """\tii.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
\tif (vk->vkCreateImage(vk->dev, &ii, nullptr, &img->image) != VK_SUCCESS) {
\t\tanaLog("newTexture: vkCreateImage failed (%lux%lux%lu format %lu, %lu samples)", (unsigned long)_width, (unsigned long)_height,
\t\t       (unsigned long)_depth, (unsigned long)_pf, (unsigned long)_samples);
\t\treturn nil;
\t}
\tVkMemoryRequirements req;
\tvk->vkGetImageMemoryRequirements(vk->dev, img->image, &req);
\tint type = -1;
\tfor (uint32_t i = 0; i < vk->memProps.memoryTypeCount; i++)
\t\tif ((req.memoryTypeBits & (1u << i)) && (vk->memProps.memoryTypes[i].propertyFlags & VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT)) {
\t\t\ttype = (int)i;
\t\t\tbreak;
\t\t}
\tfor (uint32_t i = 0; type < 0 && i < vk->memProps.memoryTypeCount; i++)
\t\tif (req.memoryTypeBits & (1u << i))
\t\t\ttype = (int)i;
\tVkMemoryAllocateInfo mai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
\tmai.allocationSize = req.size;
\tmai.memoryTypeIndex = (uint32_t)type;
\tif (vk->vkAllocateMemory(vk->dev, &mai, nullptr, &img->mem) != VK_SUCCESS) {
\t\tanaLog("newTexture: out of memory (%llu bytes)", (unsigned long long)req.size);
\t\treturn nil;
\t}
\tvk->vkBindImageMemory(vk->dev, img->image, img->mem, 0);
\timg->bytes = req.size;"""

h4_new = """\tii.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
\tbool reused = false;
\tif (_linearInit && !surf && img->levels == 1 && img->layers == 1 && img->samples == 1 && img->extent.depth == 1) {
\t\timg->recycle = true;
\t\timg->createFlags = (uint32_t)ii.flags;
\t\tstd::lock_guard<std::mutex> g(gRecImagesLock);
\t\tauto it = gRecImages.find(recKey(img.get()));
\t\tif (it != gRecImages.end()) {
\t\t\timg->image = it->second.image;
\t\t\timg->mem = it->second.mem;
\t\t\timg->bytes = it->second.bytes;
\t\t\tgRecImageBytes -= it->second.bytes;
\t\t\tgRecImages.erase(it);
\t\t\treused = true;
\t\t}
\t}
\tif (img->recycle) {
\t\tconst uint32_t k = reused ? ++gRecImageReused : ++gRecImageMade;
\t\tif (!reused && (k & (k - 1)) == 0)
\t\t\tanaLog("linear texture images: %u made, %u used again (%llu KiB kept)", k, gRecImageReused.load(),
\t\t\t       (unsigned long long)(gRecImageBytes >> 10));
\t}
\tif (!reused) {
\t\tif (vk->vkCreateImage(vk->dev, &ii, nullptr, &img->image) != VK_SUCCESS) {
\t\t\tanaLog("newTexture: vkCreateImage failed (%lux%lux%lu format %lu, %lu samples)", (unsigned long)_width, (unsigned long)_height,
\t\t\t       (unsigned long)_depth, (unsigned long)_pf, (unsigned long)_samples);
\t\t\treturn nil;
\t\t}
\t\tVkMemoryRequirements req;
\t\tvk->vkGetImageMemoryRequirements(vk->dev, img->image, &req);
\t\tint type = -1;
\t\tfor (uint32_t i = 0; i < vk->memProps.memoryTypeCount; i++)
\t\t\tif ((req.memoryTypeBits & (1u << i)) && (vk->memProps.memoryTypes[i].propertyFlags & VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT)) {
\t\t\t\ttype = (int)i;
\t\t\t\tbreak;
\t\t\t}
\t\tfor (uint32_t i = 0; type < 0 && i < vk->memProps.memoryTypeCount; i++)
\t\t\tif (req.memoryTypeBits & (1u << i))
\t\t\t\ttype = (int)i;
\t\tVkMemoryAllocateInfo mai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
\t\tmai.allocationSize = req.size;
\t\tmai.memoryTypeIndex = (uint32_t)type;
\t\tif (vk->vkAllocateMemory(vk->dev, &mai, nullptr, &img->mem) != VK_SUCCESS) {
\t\t\tanaLog("newTexture: out of memory (%llu bytes)", (unsigned long long)req.size);
\t\t\treturn nil;
\t\t}
\t\tvk->vkBindImageMemory(vk->dev, img->image, img->mem, 0);
\t\timg->bytes = req.size;
\t}"""
assert h4_old in s, "h4_old not found"
s = s.replace(h4_old, h4_new, 1)

open(p, "w").write(s)
print("MERGED texture.mm cleanly!")
PY
rm -f runtime/texture.mm.rej
# Ensure <map> is included if needed
grep -q '<map>' runtime/texture.mm || sed -i '1i #include <map>' runtime/texture.mm
grep -q '<tuple>' runtime/texture.mm || sed -i '1i #include <tuple>' runtime/texture.mm
grep -q '<atomic>' runtime/texture.mm || sed -i '1i #include <atomic>' runtime/texture.mm
