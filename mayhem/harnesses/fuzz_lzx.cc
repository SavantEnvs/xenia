// LZX-compressed XEX image data: lzx_decompress (src/xenia/cpu/lzx.cc +
// third_party/mspack). First byte selects the window size (2^15..2^21, the
// range the LZX format defines).
#include <vector>

#include "xenia/cpu/lzx.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (size < 1) return -1;
  uint32_t window_bits = 15 + (data[0] % 7);
  std::vector<uint8_t> out(1 << 18);
  lzx_decompress(data + 1, size - 1, out.data(), out.size(), 1u << window_bits,
                 nullptr, 0);
  return 0;
}
