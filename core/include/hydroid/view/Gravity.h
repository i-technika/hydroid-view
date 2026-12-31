// Copyright (C) 2006 The Android Open Source Project
// Licensed under the Apache License, Version 2.0 (see LICENSE).
// Changed for hydroid-view: ported from Java, Gravity of AOSP's android17-qpr2-release.

#pragma once

#include <cstdint>

#include "hydroid/view/Int.h"
#include "hydroid/view/LayoutDirection.h"

namespace hydroid::view {

// The bits of android.view.Gravity.
namespace gravity {

inline constexpr int32_t kNone = 0;
inline constexpr int32_t kAxisSpecified = 1;
inline constexpr int32_t kAxisYShift = 4;
inline constexpr int32_t kLeft = 0x03;
inline constexpr int32_t kRight = 0x05;
inline constexpr int32_t kTop = 0x30;
inline constexpr int32_t kBottom = 0x50;
inline constexpr int32_t kCenterHorizontal = 0x01;
inline constexpr int32_t kCenterVertical = 0x10;
inline constexpr int32_t kCenter = kCenterVertical | kCenterHorizontal;
inline constexpr int32_t kFillHorizontal = kLeft | kRight;
inline constexpr int32_t kFillVertical = kTop | kBottom;
inline constexpr int32_t kFill = kFillVertical | kFillHorizontal;
inline constexpr int32_t kClipHorizontal = 0x08;
inline constexpr int32_t kClipVertical = 0x80;
inline constexpr int32_t kRelativeLayoutDirection = 0x00800000;
inline constexpr int32_t kStart = kRelativeLayoutDirection | kLeft;
inline constexpr int32_t kEnd = kRelativeLayoutDirection | kRight;
inline constexpr int32_t kHorizontalMask = 0x07;
inline constexpr int32_t kVerticalMask = 0x70;
inline constexpr int32_t kRelativeHorizontalMask = kStart | kEnd;

// As Gravity.getAbsoluteGravity: START and END as LEFT or RIGHT.
int32_t getAbsolute(int32_t gravity, LayoutDirection direction);

struct Rect {
  Int left, top, right, bottom;
};

// As Gravity.apply: where something of a width and height goes in `container`.
Rect apply(int32_t gravity, Int width, Int height, const Rect& container,
           LayoutDirection direction);

}  // namespace gravity

}  // namespace hydroid::view
