// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Gravity of AOSP's android17-qpr2-release.

#include "hydroid/view/Gravity.h"

namespace hydroid::view::gravity {

int32_t getAbsolute(int32_t gravity, LayoutDirection direction) {
  if ((gravity & kRelativeLayoutDirection) == 0) return gravity;
  const bool rtl = direction == LayoutDirection::Rtl;
  int32_t result = gravity;
  if ((result & kStart) == kStart) {
    result = (result & ~kStart) | (rtl ? kRight : kLeft);
  } else if ((result & kEnd) == kEnd) {
    result = (result & ~kEnd) | (rtl ? kLeft : kRight);
  }
  return result & ~kRelativeLayoutDirection;
}

}  // namespace hydroid::view::gravity
