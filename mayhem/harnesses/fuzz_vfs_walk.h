// Walk every entry of a mounted vfs device and read each file, as
// src/xenia/vfs/vfs_dump.cc does.
#ifndef XENIA_MAYHEM_FUZZ_VFS_WALK_H_
#define XENIA_MAYHEM_FUZZ_VFS_WALK_H_

#include <algorithm>
#include <queue>
#include <vector>

#include "xenia/vfs/device.h"
#include "xenia/vfs/entry.h"
#include "xenia/vfs/file.h"

static void WalkDevice(xe::vfs::Device* device) {
  std::queue<xe::vfs::Entry*> q;
  q.push(device->ResolvePath("/"));
  std::vector<uint8_t> buf(64 * 1024);
  size_t visited = 0;
  while (!q.empty() && visited < 4096) {
    xe::vfs::Entry* e = q.front();
    q.pop();
    if (!e) continue;
    ++visited;
    for (auto& c : e->children()) q.push(c.get());
    if (e->attributes() & xe::vfs::kFileAttributeDirectory) continue;
    xe::vfs::File* f = nullptr;
    if (e->Open(xe::vfs::FileAccess::kFileReadData, &f) != 0 || !f) continue;
    size_t n = 0;
    f->ReadSync(buf.data(), std::min<size_t>(e->size(), buf.size()), 0, &n);
    f->Destroy();
  }
}

#endif  // XENIA_MAYHEM_FUZZ_VFS_WALK_H_
