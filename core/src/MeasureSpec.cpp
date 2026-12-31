// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, View of AOSP's android17-qpr2-release.

#include "hydroid/view/MeasureSpec.h"

namespace hydroid::view {

MeasureSpec MeasureSpec::adjust(int32_t delta) const {
  if (mode() == Mode::Unspecified) return *this;
  // Java's int wraps around, and what is below 0 then is 0.
  const auto sum =
      static_cast<int32_t>(static_cast<uint32_t>(size()) + static_cast<uint32_t>(delta));
  return {sum < 0 ? 0 : sum, mode()};
}

std::string MeasureSpec::toString() const {
  std::string text = "MeasureSpec: ";
  switch (mode()) {
    case Mode::Unspecified: text += "UNSPECIFIED "; break;
    case Mode::Exactly: text += "EXACTLY "; break;
    case Mode::AtMost: text += "AT_MOST "; break;
    default:  // Both bits, which is no mode. Android writes the int.
      text += std::to_string(static_cast<int32_t>(mode())) + " ";
  }
  return text + std::to_string(size());
}

int32_t resolveSizeAndState(int32_t size, MeasureSpec spec, int32_t childMeasuredState) {
  int32_t result = size;
  if (spec.mode() == MeasureSpec::Mode::AtMost) {
    if (spec.size() < size) result = spec.size() | kMeasuredStateTooSmall;
  } else if (spec.mode() == MeasureSpec::Mode::Exactly) {
    result = spec.size();
  }
  return result | (childMeasuredState & kMeasuredStateMask);
}

int32_t resolveSize(int32_t size, MeasureSpec spec) {
  return resolveSizeAndState(size, spec, 0) & kMeasuredSizeMask;
}

int32_t getDefaultSize(int32_t size, MeasureSpec spec) {
  const MeasureSpec::Mode mode = spec.mode();
  return mode == MeasureSpec::Mode::AtMost || mode == MeasureSpec::Mode::Exactly ? spec.size()
                                                                                 : size;
}

}  // namespace hydroid::view
