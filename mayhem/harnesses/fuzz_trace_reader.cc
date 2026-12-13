// GPU trace (.xtr) files read by the trace viewer/dump tools:
// xe::gpu::TraceReader::Open parses the command stream of every frame.
#include "fuzz_common.h"
#include "xenia/gpu/trace_reader.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  // KNOWN UPSTREAM BUG, reported with this integration: for a zero-byte file
  // MappedMemory maps nothing (data() == nullptr) and TraceReader::Open reads
  // header->version through it with no size check (trace_reader.cc:49). That
  // one input would stop every run before any mutation, so it is set aside
  // here; all non-empty inputs, including headers shorter than TraceHeader,
  // still reach Open.
  if (size == 0) return -1;
  FuzzTempFile file(data, size, ".xtr");
  xe::gpu::TraceReader reader;
  if (!reader.Open(file.path())) return 0;
  size_t commands = 0;
  for (int i = 0; i < reader.frame_count(); ++i) {
    commands += reader.frame(i)->commands.size();
  }
  (void)commands;
  reader.Close();
  return 0;
}
