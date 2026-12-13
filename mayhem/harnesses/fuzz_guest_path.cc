// Guest-supplied directory query patterns and paths (NtQueryDirectoryFile,
// file opens): WildcardEngine and the xe::utf8 guest path helpers.
#include <string>
#include <string_view>

#include "xenia/base/filesystem_wildcard.h"
#include "xenia/base/utf8.h"

#include "third_party/utfcpp/source/utf8.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  std::string_view in(reinterpret_cast<const char*>(data), size);
  // xe::utf8 operates on UTF-8 text (it throws utf8::invalid_utf8 otherwise);
  // guest strings are converted to UTF-8 before they reach it.
  if (!::utf8::is_valid(in.begin(), in.end())) return -1;
  size_t nul = in.find('\0');
  std::string_view pattern = in.substr(0, nul);
  std::string_view str =
      nul == std::string_view::npos ? std::string_view() : in.substr(nul + 1);

  xe::filesystem::WildcardEngine engine;
  engine.SetRule(pattern);
  (void)engine.Match(str);

  namespace u = xe::utf8;
  std::string canon = u::canonicalize_guest_path(str);
  (void)u::find_name_from_guest_path(canon);
  (void)u::find_base_name_from_guest_path(str);
  (void)u::find_base_guest_path(str);
  (void)u::split_path(str);
  (void)u::join_guest_paths(pattern, str);
  (void)u::fix_guest_path_separators(str);
  (void)u::lower_ascii(str);
  (void)u::equal_case(pattern, str);
  (void)u::count(str);
  return 0;
}
