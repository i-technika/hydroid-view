#pragma once

#include <cstdint>

#include "hydroid/view/Int.h"

// Java rounds after every operation, so a product and a sum must not become one operation, which
// is what compilers do for CPUs that have it (ARM64). GCC has no such pragma, and gets a flag from
// CMakeLists.txt instead.
#if defined(__clang__)
#pragma STDC FP_CONTRACT OFF
#endif

namespace hydroid::view::constraint {

// The conversions that Java does by itself.
inline float toFloat(int32_t value) { return static_cast<float>(value); }

}  // namespace hydroid::view::constraint
