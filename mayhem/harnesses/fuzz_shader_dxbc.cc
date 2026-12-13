// Xenos shader microcode -> DXBC translation, as xenia-gpu-shader-compiler
// does with --shader_output_type=dxbc (shader_compiler_main.cc:115-190):
// Shader + AnalyzeUcode, then DxbcShaderTranslator built with a zero vendor
// ID (no GPU, no D3D device) and TranslateAnalyzedShader on the default
// modification. First byte: bit 0 picks vertex/pixel shader, bit 1 is
// --shader_output_bindless_resources, bit 2 is
// --shader_output_pixel_shader_interlock (the EDRAM ROV path); the rest are
// big-endian ucode dwords, the same layout as the shader-ucode target.
#include <cstring>
#include <memory>
#include <vector>

#include "xenia/base/string_buffer.h"
#include "xenia/gpu/dxbc_shader_translator.h"
#include "xenia/gpu/shader.h"
#include "xenia/gpu/xenos.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (size < 1) return -1;
  using namespace xe::gpu;
  auto type = (data[0] & 1) ? xenos::ShaderType::kPixel
                            : xenos::ShaderType::kVertex;
  bool bindless = (data[0] & 2) != 0;
  bool rov = (data[0] & 4) != 0;
  size_t dwords = (size - 1) / 4;
  std::vector<uint32_t> ucode(dwords);
  if (dwords) memcpy(ucode.data(), data + 1, dwords * 4);
  auto shader = std::make_unique<Shader>(type, 0, ucode.data(), ucode.size(),
                                         std::endian::big);
  xe::StringBuffer sb;
  shader->AnalyzeUcode(sb);

  DxbcShaderTranslator translator(xe::ui::GraphicsProvider::GpuVendorID(0),
                                  bindless, rov);
  uint64_t modification =
      type == xenos::ShaderType::kVertex
          ? translator.GetDefaultVertexShaderModification(
                xenos::kMaxShaderTempRegisters,
                Shader::HostVertexShaderType::kVertex)
          : translator.GetDefaultPixelShaderModification(
                xenos::kMaxShaderTempRegisters);
  Shader::Translation* translation =
      shader->GetOrCreateTranslation(modification);
  translator.TranslateAnalyzedShader(*translation);
  return 0;
}
