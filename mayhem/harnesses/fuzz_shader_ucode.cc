// Xenos shader microcode analysis + disassembly, as xenia-gpu-shader-compiler
// does with --shader_output_type=ucode. First byte picks vertex/pixel shader,
// the rest are big-endian ucode dwords.
#include <cstring>
#include <vector>

#include "xenia/base/string_buffer.h"
#include "xenia/gpu/shader.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (size < 1) return -1;
  auto type = (data[0] & 1) ? xe::gpu::xenos::ShaderType::kPixel
                            : xe::gpu::xenos::ShaderType::kVertex;
  size_t dwords = (size - 1) / 4;
  std::vector<uint32_t> ucode(dwords);
  if (dwords) memcpy(ucode.data(), data + 1, dwords * 4);
  xe::gpu::Shader shader(type, 0, ucode.data(), ucode.size(),
                         std::endian::big);
  xe::StringBuffer sb;
  shader.AnalyzeUcode(sb);
  return 0;
}
