// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Gravity of AOSP's android17-qpr2-release.

#include "hydroid/view/Gravity.h"

namespace hydroid::view::gravity {

namespace {

// The bits of one axis.
constexpr int32_t kPullBefore = 2;
constexpr int32_t kPullAfter = 4;
constexpr int32_t kClip = 8;

void applyAxis(int32_t bits, Int size, Int containerStart, Int containerEnd, Int& start, Int& end) {
  switch (bits & (kPullBefore | kPullAfter)) {
    case 0:
      start = containerStart + (containerEnd - containerStart - size) / 2;
      end = start + size;
      break;
    case kPullBefore:
      start = containerStart;
      end = start + size;
      break;
    case kPullAfter:
      end = containerEnd;
      start = end - size;
      break;
    default:
      start = containerStart;
      end = containerEnd;
      return;
  }
  if ((bits & kClip) == 0) return;
  if (start < containerStart) start = containerStart;
  if (end > containerEnd) end = containerEnd;
}

}  // namespace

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

Rect apply(int32_t gravity, Int width, Int height, const Rect& container,
           LayoutDirection direction) {
  const int32_t absolute = getAbsolute(gravity, direction);
  Rect result;
  applyAxis(absolute, width, container.left, container.right, result.left, result.right);
  applyAxis(absolute >> kAxisYShift, height, container.top, container.bottom, result.top,
            result.bottom);
  return result;
}

}  // namespace hydroid::view::gravity
