// GDFX / XGD disc image loader:
// xe::vfs::DiscImageDevice::Initialize, then walk + read all entries.
#include <memory>

#include "fuzz_common.h"
#include "fuzz_vfs_walk.h"
#include "xenia/vfs/devices/disc_image_device.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  FuzzTempFile file(data, size, ".iso");
  auto device =
      std::make_unique<xe::vfs::DiscImageDevice>("\\FUZZ", file.path());
  if (!device->Initialize()) return 0;
  WalkDevice(device.get());
  return 0;
}
