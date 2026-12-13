// XDBF game metadata (title, icon, string tables, achievements) as read from
// every title's resources: xe::kernel::util::XdbfGameData.
#include "xenia/kernel/util/xdbf_utils.h"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  xe::kernel::util::XdbfGameData xdbf(data, size);
  if (!xdbf.is_valid()) return 0;
  (void)xdbf.title();
  (void)xdbf.icon();
  auto def = xdbf.default_language();
  for (uint32_t l = 1; l < static_cast<uint32_t>(xe::XLanguage::kMaxLanguages);
       ++l) {
    auto lang = static_cast<xe::XLanguage>(l);
    (void)xdbf.GetExistingLanguage(lang);
    (void)xdbf.title(lang);
  }
  for (const auto& ach : xdbf.GetAchievements()) {
    (void)xdbf.GetStringTableEntry(def, ach.label_id);
    (void)xdbf.GetStringTableEntry(def, ach.description_id);
    (void)xdbf.GetStringTableEntry(def, ach.unachieved_id);
  }
  return 0;
}
