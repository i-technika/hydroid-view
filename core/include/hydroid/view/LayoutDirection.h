#pragma once

#include <cstdint>

namespace hydroid::view {

// With the values of View.LAYOUT_DIRECTION_*. A resolved direction is Ltr or Rtl.
enum class LayoutDirection : int32_t { Ltr = 0, Rtl = 1, Inherit = 2, Locale = 3 };

}  // namespace hydroid::view
