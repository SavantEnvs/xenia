// Shared helpers for the xenia fuzz harnesses (mayhem/ layer).
#ifndef XENIA_MAYHEM_FUZZ_COMMON_H_
#define XENIA_MAYHEM_FUZZ_COMMON_H_

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <unistd.h>

// The xenia device/trace loaders take a host path (fopen/mmap), so the input
// is written to a fresh scratch file under $TMPDIR, removed after each run.
class FuzzTempFile {
 public:
  FuzzTempFile(const uint8_t* data, size_t size, const char* suffix = "") {
    const char* tmp = getenv("TMPDIR");
    path_ = std::string(tmp && *tmp ? tmp : "/tmp") + "/xenia-fuzz-XXXXXX" + suffix;
    int fd = mkstemps(&path_[0], static_cast<int>(std::string(suffix).size()));
    if (fd < 0) abort();
    size_t off = 0;
    while (off < size) {
      ssize_t n = write(fd, data + off, size - off);
      if (n <= 0) abort();
      off += static_cast<size_t>(n);
    }
    close(fd);
  }
  ~FuzzTempFile() { unlink(path_.c_str()); }
  const std::string& path() const { return path_; }

 private:
  std::string path_;
};

#endif  // XENIA_MAYHEM_FUZZ_COMMON_H_
