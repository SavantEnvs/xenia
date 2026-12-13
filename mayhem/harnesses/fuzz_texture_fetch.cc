// Guest texture fetch constants (from the guest-written GPU register file):
// texture_util size/layout derivation and TextureInfo::Prepare.
#include <cstring>

#include "xenia/gpu/texture_info.h"
#include "xenia/gpu/texture_util.h"
#include "xenia/gpu/xenos.h"

using namespace xe::gpu;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  xenos::xe_gpu_texture_fetch_t fetch;
  if (size < sizeof(fetch)) return -1;
  memcpy(&fetch, data, sizeof(fetch));

  uint32_t w, h, d, base_page, mip_page, mip_min, mip_max;
  texture_util::GetSubresourcesFromFetchConstant(fetch, &w, &h, &d, &base_page,
                                                 &mip_page, &mip_min, &mip_max);
  texture_util::TextureGuestLayout layout =
      texture_util::GetGuestTextureLayout(
          fetch.dimension, fetch.pitch, w + 1, h + 1, d + 1, fetch.tiled,
          fetch.format, fetch.packed_mips, base_page != 0, mip_max);
  (void)layout;
  (void)texture_util::SwizzleSigns(fetch);

  TextureInfo info;
  if (TextureInfo::Prepare(fetch, &info)) {
    for (uint32_t mip = 0; mip <= info.mip_levels(); ++mip) {
      uint32_t offset_x, offset_y;
      (void)info.GetMipLocation(mip, &offset_x, &offset_y, true);
      (void)info.GetMipExtent(mip, true);
    }
  }
  return 0;
}
