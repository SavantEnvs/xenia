// PM4 command-buffer packets (type 0-3) as decoded for traces/debugging:
// xe::gpu::PacketDisassembler::DisasmPacket over a guest command stream.
#include <cstring>
#include <vector>

#include "xenia/gpu/packet_disassembler.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  // DisasmPacket takes no length (the ring buffer is guest memory and a packet
  // carries its own count of up to 0x3FFF dwords), so the stream is placed in
  // a buffer padded past the largest packet a header can describe.
  constexpr size_t kPad = (0x4000 + 2) * 4;
  std::vector<uint8_t> buf(size + kPad, 0);
  if (size) memcpy(buf.data(), data, size);
  size_t off = 0;
  while (off + 4 <= size) {
    xe::gpu::PacketInfo info = {};
    if (!xe::gpu::PacketDisassembler::DisasmPacket(buf.data() + off, &info))
      break;
    off += (static_cast<size_t>(info.count) + 1) * 4;
  }
  return 0;
}
