// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, ViewGroup.MarginLayoutParams of AOSP's
// android17-qpr2-release.

#include "hydroid/view/LayoutParams.h"

namespace hydroid::view {

MarginLayoutParams::MarginLayoutParams(const LayoutParams& source)
    : LayoutParams(source.width, source.height) {
  if (const MarginLayoutParams* margins = source.asMargin()) *this = *margins;
}

void MarginLayoutParams::setMargins(int32_t left, int32_t top, int32_t right, int32_t bottom) {
  leftMargin = left;
  topMargin = top;
  rightMargin = right;
  bottomMargin = bottom;
  needsResolution_ = isMarginRelative();
}

void MarginLayoutParams::setMarginStart(int32_t start) {
  start_ = start;
  needsResolution_ = true;
}

void MarginLayoutParams::setMarginEnd(int32_t end) {
  end_ = end;
  needsResolution_ = true;
}

int32_t MarginLayoutParams::getMarginStart() {
  if (start_ != kUndefined) return start_;
  if (needsResolution_) resolveMargins();
  return direction_ == LayoutDirection::Rtl ? rightMargin : leftMargin;
}

int32_t MarginLayoutParams::getMarginEnd() {
  if (end_ != kUndefined) return end_;
  if (needsResolution_) resolveMargins();
  return direction_ == LayoutDirection::Rtl ? leftMargin : rightMargin;
}

void MarginLayoutParams::resolveLayoutDirection(LayoutDirection direction) {
  if (direction != direction_) {
    direction_ = direction;
    needsResolution_ = isMarginRelative();
  }
  if (isMarginRelative() && needsResolution_) resolveMargins();
}

void MarginLayoutParams::resolveMargins() {
  const int32_t start = start_ != kUndefined ? start_ : 0;
  const int32_t end = end_ != kUndefined ? end_ : 0;
  const bool rtl = direction_ == LayoutDirection::Rtl;
  leftMargin = rtl ? end : start;
  rightMargin = rtl ? start : end;
  needsResolution_ = false;
}

}  // namespace hydroid::view
